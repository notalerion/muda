#pragma once

#include <qmediaplayer.h>
#include <qobject.h>
#include <qpointer.h>
#include <qqmlintegration.h>
#include <qquickitem.h>
#include <qrect.h>
#include <qsize.h>
#include <qtimer.h>
#include <qurl.h>
#include <qvariantanimation.h>

namespace caelestia::shell::multimedia {

class SharedVideoStream;

class VisualSource : public QObject {
    Q_OBJECT
    QML_NAMED_ELEMENT(VisualSource)

    Q_PROPERTY(caelestia::shell::multimedia::VisualSource::Type type READ type NOTIFY typeChanged)
    Q_PROPERTY(bool videoReady READ videoReady NOTIFY videoReadyChanged)
    // The decode size for imagePath, in logical pixels for scalable sources and device pixels otherwise
    Q_PROPERTY(QSize sourceSize READ sourceSize NOTIFY sourceSizeChanged)
    // Where to draw the image or video in sizeSource, may overflow it so the texture maps 1:1 to device pixels
    Q_PROPERTY(QRectF imageRect READ imageRect NOTIFY imageRectChanged)
    // The stored picture of source, of its first frame when type is Live; source itself when it cannot be stored.
    // Empty until it is made and while the video is ready
    Q_PROPERTY(QUrl imagePath READ imagePath NOTIFY imagePathChanged)
    Q_PROPERTY(QString source READ source WRITE setSource NOTIFY sourceChanged)
    Q_PROPERTY(bool playing READ playing WRITE setPlaying NOTIFY playingChanged)
    // How long a paused video stays loaded, in milliseconds
    Q_PROPERTY(int unloadDelay READ unloadDelay WRITE setUnloadDelay NOTIFY unloadDelayChanged)
    Q_PROPERTY(caelestia::shell::multimedia::VisualSource::FillMode fillMode READ fillMode WRITE setFillMode NOTIFY
            fillModeChanged)
    // A QML VideoOutput element from QtMultimedia
    Q_PROPERTY(QObject* videoOutput READ videoOutput WRITE setVideoOutput NOTIFY videoOutputChanged)
    // A QML item to use for the size of the loaded media
    Q_PROPERTY(QQuickItem* sizeSource READ sizeSource WRITE setSizeSource NOTIFY sizeSourceChanged)

public:
    enum class Type : quint8 {
        Unknown,
        Still,
        Live,
    };
    Q_ENUM(Type)

    enum class FillMode : quint8 {
        Stretch = 0,
        PreserveAspectFit,
        PreserveAspectCrop,
    };
    Q_ENUM(FillMode)

    explicit VisualSource(QObject* parent = nullptr);
    ~VisualSource() override;

    [[nodiscard]] Type type() const { return m_type; }
    [[nodiscard]] bool videoReady() const { return m_videoReady; }
    [[nodiscard]] QSize sourceSize() const { return m_sourceSize; }
    [[nodiscard]] QRectF imageRect() const { return m_imageRect; }
    [[nodiscard]] QUrl imagePath() const { return m_imagePath; }

    [[nodiscard]] QString source() const { return m_source; }
    void setSource(const QString& source);

    [[nodiscard]] bool playing() const { return m_playing; }
    void setPlaying(bool playing);

    [[nodiscard]] int unloadDelay() const { return m_unloadDelay; }
    void setUnloadDelay(int unloadDelay);

    [[nodiscard]] FillMode fillMode() const { return m_fillMode; }
    void setFillMode(FillMode fillMode);

    [[nodiscard]] QObject* videoOutput() const { return m_videoOutput; }
    void setVideoOutput(QObject* videoOutput);

    [[nodiscard]] QQuickItem* sizeSource() const { return m_sizeSource; }
    void setSizeSource(QQuickItem* sizeSource);

    bool eventFilter(QObject* watched, QEvent* event) override;

signals:
    void typeChanged();
    void videoReadyChanged();
    void sourceSizeChanged();
    void imageRectChanged();
    void imagePathChanged();
    void sourceChanged();
    void playingChanged();
    void unloadDelayChanged();
    void fillModeChanged();
    void videoOutputChanged();
    void sizeSourceChanged();

private:
    void setType(Type type);
    void setVideoReady(bool videoReady);
    void setSourceSize(const QSize& sourceSize);
    void updateImageRect();
    void setImagePath(const QUrl& imagePath);
    void load();
    void setLocalPath(const QString& path);
    void scheduleRefresh();
    void refresh();
    void loadBucket();
    void show(const QUrl& picture, const QSize& decoded = {});
    void watchWindow(QQuickWindow* window);
    void onFirstVideoFrame();
    void onStreamUnloaded();
    void syncPlayer();
    void detachStream();
    [[nodiscard]] QVideoSink* targetSink() const;
    [[nodiscard]] QUrl rawUrl() const;
    [[nodiscard]] Qt::AspectRatioMode aspectMode() const;

    friend class SharedVideoStream;

    Type m_type = Type::Unknown;
    bool m_videoReady = false;
    QSize m_sourceSize;
    QRectF m_imageRect;
    bool m_scalable = false;
    QUrl m_imagePath;
    QString m_source;
    QString m_localPath;
    bool m_playing = false;
    int m_unloadDelay = 0;
    FillMode m_fillMode = FillMode::PreserveAspectCrop;
    QObject* m_videoOutput = nullptr;
    QPointer<QVideoSink> m_targetSink;
    QQuickItem* m_sizeSource = nullptr;
    QString m_key;
    QSize m_bucket;
    QUrl m_picture;
    bool m_refreshQueued = false;
    QPointer<QQuickWindow> m_window;
    QMetaObject::Connection m_windowConn;
    SharedVideoStream* m_stream = nullptr;
};

} // namespace caelestia::shell::multimedia
