#include "visualsource.hpp"

#include <qcoreevent.h>
#include <qhash.h>
#include <qmimedatabase.h>
#include <qqmlengine.h>
#include <qquickwindow.h>
#include <qscopeguard.h>
#include <qset.h>
#include <qvideoframe.h>
#include <qvideosink.h>

#include <algorithm>
#include <cmath>
#include <cstring>

#include <dlfcn.h>
#include <link.h>

#include "imagecache.hpp"
#include "ktxencoder.hpp"
#include "remotecache.hpp"
#include "storedpicture.hpp"

namespace caelestia::shell::multimedia {

namespace {

constexpr int k_easeDuration = 200;
constexpr qreal k_minRate = 0.1;

QVideoSink* resolveVideoSink(QObject* output) {
    if (!output)
        return nullptr;
    if (auto* sink = qobject_cast<QVideoSink*>(output))
        return sink;
    return output->property("videoSink").value<QVideoSink*>();
}

// Qt tells FFmpeg to take a thread for each core, and each thread keeps pictures and tables of its own: 16 of them for a film
// that the graphics card decodes. Qt has no setting for it, so FFmpeg is told of fewer cores. It is loaded with the first player
void limitDecoderThreads() {
    static const bool done = [] {
        dl_iterate_phdr(
            [](dl_phdr_info* info, size_t, void*) {
                if (!info->dlpi_name || !std::strstr(info->dlpi_name, "/libavutil.so"))
                    return 0;
                if (void* lib = dlopen(info->dlpi_name, RTLD_LAZY | RTLD_NOLOAD)) {
                    if (auto* force = reinterpret_cast<void (*)(int)>(dlsym(lib, "av_cpu_force_count")))
                        force(3); // four threads: enough for 4K without a graphics card
                    dlclose(lib);
                }
                return 1;
            },
            nullptr);
        return true;
    }();
    Q_UNUSED(done);
}

} // namespace

// One decoder and frame clock per local video file, shared across all screens showing it.
class SharedVideoStream : public QObject {
public:
    static SharedVideoStream* acquire(const QString& path, VisualSource* watcher) {
        auto& map = streams();
        auto* stream = map.value(path, nullptr);
        if (!stream) {
            stream = new SharedVideoStream(path);
            map.insert(path, stream);
        }
        stream->m_watchers.insert(watcher);
        return stream;
    }

    void release(VisualSource* watcher) {
        m_active.remove(watcher);
        m_watchers.remove(watcher);
        if (m_watchers.isEmpty()) {
            streams().remove(m_path);
            unload();
            delete this;
        } else {
            sync();
        }
    }

    void setActive(VisualSource* watcher, bool active) {
        if (active) {
            m_active.insert(watcher);
            if (m_lastFrame.isValid()) {
                if (auto* sink = watcher->targetSink())
                    sink->setVideoFrame(m_lastFrame);
                watcher->onFirstVideoFrame();
            }
        } else {
            m_active.remove(watcher);
        }

        sync();
    }

    void refreshSink(VisualSource* watcher) {
        if (!m_active.contains(watcher) || !m_lastFrame.isValid())
            return;
        if (auto* sink = watcher->targetSink())
            sink->setVideoFrame(m_lastFrame);
        watcher->onFirstVideoFrame();
    }

    void sync() {
        const bool wantPlay = !m_active.isEmpty();

        int maxUnloadDelay = 0;
        for (const auto* w : std::as_const(m_watchers))
            maxUnloadDelay = std::max(maxUnloadDelay, w->unloadDelay());
        m_unloadTimer.setInterval(maxUnloadDelay);

        const auto url = QUrl::fromLocalFile(m_path);
        if (m_player.source() == url) {
            if (m_loading)
                return;

            if (wantPlay) {
                m_unloadTimer.stop();
                if (m_player.playbackState() != QMediaPlayer::PlayingState)
                    m_player.play();
                easeTo(1.0);
            } else if (m_lastFrame.isValid()) {
                easeTo(k_minRate);
            } else {
                unload();
            }
            return;
        }

        if (wantPlay) {
            m_unloadTimer.stop();
            m_loading = true;
            m_player.setSource(url);
        }
    }

private:
    static QHash<QString, SharedVideoStream*>& streams() {
        static QHash<QString, SharedVideoStream*> s_streams;
        return s_streams;
    }

    explicit SharedVideoStream(QString path)
        : m_path(std::move(path)) {
        limitDecoderThreads();
        m_player.setLoops(QMediaPlayer::Infinite);
        m_player.setAudioOutput(nullptr);
        m_player.setVideoSink(&m_sink);

        QObject::connect(&m_player, &QMediaPlayer::mediaStatusChanged, this, [this](QMediaPlayer::MediaStatus status) {
            if (status != QMediaPlayer::LoadedMedia || !m_loading)
                return;

            m_loading = false;
            if (m_position > 0)
                m_player.setPosition(m_position);

            if (!m_active.isEmpty()) {
                m_player.setPlaybackRate(k_minRate);
                m_player.play();
                easeTo(1.0);
            } else {
                m_player.pause();
                m_unloadTimer.start();
            }
        });

        QObject::connect(&m_sink, &QVideoSink::videoFrameChanged, this, [this](const QVideoFrame& frame) {
            if (!frame.isValid())
                return;

            m_lastFrame = frame;
            const auto targets = m_active;
            for (auto* vs : targets) {
                if (!m_active.contains(vs))
                    continue;
                if (auto* s = vs->targetSink())
                    s->setVideoFrame(frame);
                vs->onFirstVideoFrame();
            }
        });

        m_rateAnim.setDuration(k_easeDuration);
        QObject::connect(&m_rateAnim, &QVariantAnimation::valueChanged, this, [this](const QVariant& rate) {
            const qreal r = rate.toReal();
            if (std::abs(m_player.playbackRate() - r) >= 0.05)
                m_player.setPlaybackRate(r);
        });
        QObject::connect(&m_rateAnim, &QVariantAnimation::finished, this, [this] {
            if (!m_active.isEmpty()) {
                m_player.setPlaybackRate(1.0);
                return;
            }
            m_player.pause();
            if (m_unloadTimer.interval() > 0)
                m_unloadTimer.start();
            else
                unload();
        });

        m_unloadTimer.setSingleShot(true);
        QObject::connect(&m_unloadTimer, &QTimer::timeout, this, [this] {
            m_position = m_player.position();
            unload();
        });
    }

    void easeTo(qreal rate) {
        if (qFuzzyCompare(m_rateAnim.endValue().toReal() + 1.0, rate + 1.0))
            return;

        m_rateAnim.stop();
        m_rateAnim.setStartValue(m_player.playbackRate());
        m_rateAnim.setEndValue(rate);
        m_rateAnim.start();
    }

    void unload() {
        m_rateAnim.stop();
        m_rateAnim.setEndValue({});
        m_unloadTimer.stop();
        m_loading = false;
        m_lastFrame = {};

        if (!m_player.source().isEmpty())
            m_player.setSource({});

        const auto watchers = m_watchers;
        for (auto* vs : watchers) {
            if (m_watchers.contains(vs))
                vs->onStreamUnloaded();
        }
    }

    QString m_path;
    QSet<VisualSource*> m_watchers;
    QSet<VisualSource*> m_active;
    QVideoFrame m_lastFrame;
    bool m_loading = false;
    qint64 m_position = 0;
    QMediaPlayer m_player;
    QVideoSink m_sink;
    QVariantAnimation m_rateAnim;
    QTimer m_unloadTimer;
};

VisualSource::VisualSource(QObject* parent)
    : QObject(parent) {
    QObject::connect(RemoteCache::instance(), &RemoteCache::updated, this, [this](const QUrl& url, const QUrl& file) {
        if (QUrl(m_source) == url)
            setLocalPath(file.toLocalFile());
    });
}

VisualSource::~VisualSource() {
    detachStream();
}

VisualSource::Type VisualSource::type() const {
    return m_type;
}

bool VisualSource::videoReady() const {
    return m_videoReady;
}

QSize VisualSource::sourceSize() const {
    return m_sourceSize;
}

QRectF VisualSource::imageRect() const {
    return m_imageRect;
}

QUrl VisualSource::imagePath() const {
    return m_imagePath;
}

QString VisualSource::source() const {
    return m_source;
}

void VisualSource::setSource(const QString& source) {
    if (m_source == source)
        return;

    m_source = source;
    emit sourceChanged();

    const QUrl url(m_source);
    if (RemoteCache::isRemote(url)) {
        m_localPath.clear();
        load();
        RemoteCache::instance()->fetch(url).then(this, [this, url](const QUrl& file) {
            if (QUrl(m_source) == url)
                setLocalPath(file.toLocalFile());
        });
    } else {
        m_localPath = url.isLocalFile() ? url.toLocalFile() : m_source;
        load();
    }
}

void VisualSource::setLocalPath(const QString& path) {
    if (m_localPath == path)
        return;

    m_localPath = path;
    load();
}

void VisualSource::load() {
    const auto provider = QUrl(m_source).scheme() == u"image";
    static const QMimeDatabase k_db;
    const auto mime =
        m_localPath.isEmpty() || provider ? QString() : k_db.mimeTypeForFile(m_localPath).name();
    // We don't use the mime type for svg checking because Qt doesn't.
    // See QQuickPixmap::isScalableImageFormat.
    const auto prettyPath = QUrl(m_source).path(QUrl::PrettyDecoded);
    m_scalable = provider || prettyPath.endsWith(u"svg") || prettyPath.endsWith(u"svgz") || prettyPath.endsWith(u"pdf");

    if (mime.startsWith(u"video/"))
        setType(Type::Live);
    else if (provider || mime.startsWith(u"image/") || mime == u"application/pdf")
        setType(Type::Still);
    else
        setType(Type::Unknown);

    detachStream();
    setVideoReady(false);
    m_key.clear();
    m_textureSize = {};
    m_preview.clear();
    refresh();
    syncPlayer();
}

bool VisualSource::playing() const {
    return m_playing;
}

void VisualSource::setPlaying(bool playing) {
    if (m_playing == playing)
        return;

    m_playing = playing;
    emit playingChanged();
    syncPlayer();
}

int VisualSource::unloadDelay() const {
    return m_unloadDelay;
}

void VisualSource::setUnloadDelay(int unloadDelay) {
    if (m_unloadDelay == unloadDelay)
        return;

    m_unloadDelay = unloadDelay;
    emit unloadDelayChanged();
    if (m_stream)
        m_stream->sync();
}

VisualSource::FillMode VisualSource::fillMode() const {
    return m_fillMode;
}

void VisualSource::setFillMode(FillMode fillMode) {
    if (m_fillMode == fillMode)
        return;

    m_fillMode = fillMode;
    emit fillModeChanged();
    refresh();
}

QObject* VisualSource::videoOutput() const {
    return m_videoOutput;
}

void VisualSource::setVideoOutput(QObject* videoOutput) {
    if (m_videoOutput == videoOutput)
        return;

    m_videoOutput = videoOutput;
    m_targetSink = resolveVideoSink(m_videoOutput);
    emit videoOutputChanged();

    if (m_stream)
        m_stream->refreshSink(this);
}

QQuickItem* VisualSource::sizeSource() const {
    return m_sizeSource;
}

void VisualSource::setSizeSource(QQuickItem* sizeSource) {
    if (m_sizeSource == sizeSource)
        return;

    if (m_sizeSource)
        QObject::disconnect(m_sizeSource, nullptr, this, nullptr);

    m_sizeSource = sizeSource;
    emit sizeSourceChanged();

    if (m_sizeSource) {
        QObject::connect(m_sizeSource, &QQuickItem::widthChanged, this, &VisualSource::scheduleRefresh);
        QObject::connect(m_sizeSource, &QQuickItem::heightChanged, this, &VisualSource::scheduleRefresh);
        QObject::connect(m_sizeSource, &QQuickItem::windowChanged, this, &VisualSource::watchWindow);
    }
    watchWindow(m_sizeSource ? m_sizeSource->window() : nullptr);
}

bool VisualSource::eventFilter(QObject* watched, QEvent* event) {
    if (event->type() == QEvent::DevicePixelRatioChange)
        refresh();
    return QObject::eventFilter(watched, event);
}

void VisualSource::setType(Type type) {
    if (m_type == type)
        return;

    m_type = type;
    emit typeChanged();
}

void VisualSource::setVideoReady(bool videoReady) {
    if (m_videoReady == videoReady)
        return;

    m_videoReady = videoReady;
    emit videoReadyChanged();
}

void VisualSource::setSourceSize(const QSize& sourceSize) {
    if (m_sourceSize == sourceSize)
        return;

    m_sourceSize = sourceSize;
    emit sourceSizeChanged();
}

// Covers the item unless a crop can map the texture 1:1 onto device pixels
void VisualSource::updateImageRect() {
    QRectF rect;
    if (m_sizeSource) {
        const auto size = m_sizeSource->size();
        const auto* window = m_sizeSource->window();
        rect.setSize(size);

        if (window && !m_textureSize.isEmpty() && m_fillMode == FillMode::PreserveAspectCrop) {
            const auto dpr = window->devicePixelRatio();
            // Truncate the overflow like the cached crop does
            const QPoint origin(
                qRound((size.width() * dpr - m_bucket.width()) / 2) - (m_textureSize.width() - m_bucket.width()) / 2,
                qRound((size.height() * dpr - m_bucket.height()) / 2) -
                    (m_textureSize.height() - m_bucket.height()) / 2);
            rect = QRectF(QPointF(origin) / dpr, QSizeF(m_textureSize) / dpr);
        }
    }

    if (m_imageRect == rect)
        return;

    m_imageRect = rect;
    emit imageRectChanged();
}

void VisualSource::setImagePath(const QUrl& imagePath) {
    if (m_imagePath == imagePath)
        return;

    m_imagePath = imagePath;
    emit imagePathChanged();
}

void VisualSource::watchWindow(QQuickWindow* window) {
    QObject::disconnect(m_windowConn);
    if (m_window)
        m_window->removeEventFilter(this);

    m_window = window;
    if (window) {
        m_windowConn = QObject::connect(window, &QWindow::screenChanged, this, &VisualSource::refresh);
        window->installEventFilter(this);
    }
    refresh();
}

void VisualSource::scheduleRefresh() {
    updateImageRect();
    if (m_refreshQueued)
        return;

    m_refreshQueued = true;
    QMetaObject::invokeMethod(
        this,
        [this] {
            if (!m_refreshQueued)
                return;
            m_refreshQueued = false;
            refresh();
        },
        Qt::QueuedConnection);
}

void VisualSource::refresh() {
    m_refreshQueued = false;
    const auto updateRect = qScopeGuard([this] {
        updateImageRect();
    });

    const auto& path = m_localPath;
    if (path.isEmpty()) {
        setImagePath({});
        return;
    }

    if (!m_sizeSource) {
        setSourceSize({});
        setImagePath(m_type == Type::Live ? QUrl() : rawUrl());
        return;
    }

    const auto* window = m_sizeSource->window();
    if (!window || m_sizeSource->size().isEmpty())
        return;

    if (m_scalable || m_type == Type::Unknown) {
        setSourceSize(m_scalable ? m_sizeSource->size().toSize() : QSize());
        setImagePath(rawUrl());
        return;
    }

    const auto bucket = ImageCache::bucketFor((m_sizeSource->size() * window->devicePixelRatio()).toSize());
    const auto key = ImageCache::keyFor(path, bucket, aspectMode());
    if (key != m_key) {
        m_key = key;
        m_bucket = bucket;
        loadBucket(bucket);
    }
}

void VisualSource::loadBucket(const QSize& bucket) {
    auto* const cache = ImageCache::instance();
    const auto& path = m_localPath;
    const auto cached = storedPicture(qmlEngine(this), cache->lookupSync(m_key));

    m_textureSize = bucket;

    if (m_type == Type::Live) {
        setSourceSize(bucket);
        m_preview = cached;
        setImagePath(m_videoReady ? QUrl() : cached);

        if (cached.isEmpty() && !m_videoReady)
            cache->storeVideo(m_key, path, bucket, aspectMode()).then(this, [this, key = m_key](bool stored) {
                if (stored && key == m_key)
                    onPreviewStored();
            });

        syncPlayer();
        return;
    }

    if (cached.isEmpty()) {
        cache->store(m_key, path, bucket, aspectMode()).then(this, [this, key = m_key](bool stored) {
            if (stored && key == m_key)
                onPictureStored();
        });
        // Qt decodes the whole image, and scales before it transforms
        const auto cover = ktx::coverFor(path, bucket);
        if (m_fillMode == FillMode::PreserveAspectCrop && cover.size.isValid())
            m_textureSize = cover.size;
        setSourceSize(cover.transposed ? bucket.transposed() : bucket);
        setImagePath(QUrl::fromLocalFile(path));
    } else {
        setSourceSize(bucket);
        setImagePath(cached);
    }
}

// Qt keeps a decoded picture in memory for as long as it shows: 8 MB for a full screen. The stored one goes to the graphics card
void VisualSource::onPictureStored() {
    const auto cached = storedPicture(qmlEngine(this), ImageCache::instance()->lookupSync(m_key));
    if (cached.isEmpty())
        return;
    m_textureSize = m_bucket;
    setImagePath(cached);
    updateImageRect();
}

void VisualSource::onPreviewStored() {
    m_preview = storedPicture(qmlEngine(this), ImageCache::instance()->lookupSync(m_key));
    if (!m_videoReady)
        setImagePath(m_preview);
}

void VisualSource::onFirstVideoFrame() {
    if (m_videoReady)
        return;

    setVideoReady(true);
    setImagePath({});
}

void VisualSource::onStreamUnloaded() {
    if (!m_preview.isEmpty()) {
        setImagePath(m_preview);
        setVideoReady(false);
        if (m_targetSink)
            m_targetSink->setVideoFrame({});
    }
}

void VisualSource::syncPlayer() {
    if (m_type != Type::Live || m_localPath.isEmpty()) {
        detachStream();
        return;
    }

    if (!m_stream)
        m_stream = SharedVideoStream::acquire(m_localPath, this);

    m_stream->setActive(this, m_playing);
}

void VisualSource::detachStream() {
    if (!m_stream)
        return;

    auto* stream = m_stream;
    m_stream = nullptr;
    stream->release(this);
}

QVideoSink* VisualSource::targetSink() const {
    return m_targetSink.data();
}

QUrl VisualSource::rawUrl() const {
    const QUrl url(m_source);
    if (RemoteCache::isRemote(url))
        return QUrl::fromLocalFile(m_localPath);
    return url.isLocalFile() || !url.scheme().isEmpty() ? url : QUrl::fromLocalFile(m_source);
}

Qt::AspectRatioMode VisualSource::aspectMode() const {
    switch (m_fillMode) {
    case FillMode::Stretch:
        return Qt::IgnoreAspectRatio;
    case FillMode::PreserveAspectFit:
        return Qt::KeepAspectRatio;
    case FillMode::PreserveAspectCrop:
        return Qt::KeepAspectRatioByExpanding;
    }

    Q_UNREACHABLE_RETURN(Qt::IgnoreAspectRatio);
}

} // namespace caelestia::shell::multimedia
