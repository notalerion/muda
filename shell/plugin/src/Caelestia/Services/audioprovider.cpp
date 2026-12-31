#include "audioprovider.hpp"

#ifdef CAELESTIA_AUDIO_ANALYSIS
#include <qloggingcategory.h>
#include <qthread.h>

#include "audiocollector.hpp"
#endif

#include "service.hpp"

#ifdef CAELESTIA_AUDIO_ANALYSIS
namespace {

Q_LOGGING_CATEGORY(lcAp, "caelestia.services.ap", QtInfoMsg)

} // namespace
#endif

namespace caelestia::shell::services {

#ifdef CAELESTIA_AUDIO_ANALYSIS
namespace {

constexpr int k_chunkMs = static_cast<int>(ac::k_chunkSize * 1000.0 / ac::k_sampleRate);
constexpr int k_silentMs = 100;

} // namespace

AudioProcessor::AudioProcessor(QObject* parent)
    : QObject(parent) {}

AudioProcessor::~AudioProcessor() {
    stop();
}

void AudioProcessor::init() {
    if (m_timer) {
        return;
    }

    m_timer = new QTimer(this);
    m_timer->setInterval(k_chunkMs);
    connect(m_timer, &QTimer::timeout, this, &AudioProcessor::tick);
}

void AudioProcessor::tick() {
    const int interval = process() ? k_chunkMs : k_silentMs;
    if (m_timer->interval() != interval) {
        m_timer->setInterval(interval);
    }
}

void AudioProcessor::start() {
    if (m_running) {
        return;
    }

    m_running = true;
    init();
    QMetaObject::invokeMethod(&AudioCollector::instance(), &AudioCollector::ref, Qt::QueuedConnection, this);
    m_timer->start();
}

void AudioProcessor::stop() {
    if (!m_running) {
        return;
    }

    m_running = false;
    if (m_timer) {
        m_timer->stop();
    }
    QMetaObject::invokeMethod(&AudioCollector::instance(), &AudioCollector::unref, Qt::QueuedConnection, this);
}

AudioProvider::AudioProvider(QObject* parent)
    : Service(parent) {}

AudioProvider::~AudioProvider() {
    if (m_thread) {
        m_thread->quit();
        m_thread->wait();
    }
}

void AudioProvider::start() {
    if (!m_processor) {
        m_processor = createProcessor();
        if (!m_processor) {
            qCWarning(lcAp) << "start: attempted to start with no processor created";
            return;
        }

        m_thread = new QThread(this);
        m_processor->moveToThread(m_thread);

        connect(m_thread, &QThread::started, m_processor, &AudioProcessor::init);
        connect(m_thread, &QThread::finished, m_processor, &AudioProcessor::deleteLater);
        connect(m_thread, &QThread::finished, m_thread, &QThread::deleteLater);

        m_thread->start();
    }

    AudioCollector::instance(); // Create instance on main thread
    QMetaObject::invokeMethod(m_processor, &AudioProcessor::start, Qt::QueuedConnection);
}

void AudioProvider::stop() {
    if (m_processor) {
        QMetaObject::invokeMethod(m_processor, &AudioProcessor::stop, Qt::QueuedConnection);
    }
}
#else
AudioProvider::AudioProvider(QObject* parent)
    : Service(parent) {}

AudioProvider::~AudioProvider() = default;

void AudioProvider::start() {}

void AudioProvider::stop() {}
#endif

} // namespace caelestia::shell::services
