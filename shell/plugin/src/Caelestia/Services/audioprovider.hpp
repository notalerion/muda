#pragma once

#include <qqmlintegration.h>
#ifdef CAELESTIA_AUDIO_ANALYSIS
#include <qtimer.h>
#endif

#include "service.hpp"

namespace caelestia::shell::services {

#ifdef CAELESTIA_AUDIO_ANALYSIS
class AudioProcessor : public QObject {
    Q_OBJECT

public:
    explicit AudioProcessor(QObject* parent = nullptr);
    ~AudioProcessor() override;

    void init();

public slots:
    void start();
    void stop();

protected:
    [[nodiscard]] virtual bool process() = 0;

private:
    void tick();

    QTimer* m_timer = nullptr;
    bool m_running = false;
};
#endif

class AudioProvider : public Service {
    Q_OBJECT

public:
    explicit AudioProvider(QObject* parent = nullptr);
    ~AudioProvider() override;

#ifdef CAELESTIA_AUDIO_ANALYSIS
protected:
    AudioProcessor* m_processor = nullptr;

    virtual AudioProcessor* createProcessor() = 0;

private:
    QThread* m_thread = nullptr;
#endif

private:
    void start() override;
    void stop() override;
};

} // namespace caelestia::shell::services
