#pragma once

#include <qqmlintegration.h>

#include <caelestia/utils/filewatcher.hpp>

#include "tickingservice.hpp"

namespace caelestia::shell::services {

class Recorder : public TickingService {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(bool running READ running NOTIFY runningChanged)
    Q_PROPERTY(bool paused READ paused NOTIFY pausedChanged)
    Q_PROPERTY(qint64 elapsed READ elapsed NOTIFY elapsedChanged)

public:
    explicit Recorder(QObject* parent = nullptr);

    [[nodiscard]] bool running() const;
    [[nodiscard]] bool paused() const;
    [[nodiscard]] qint64 elapsed() const;

signals:
    void runningChanged();
    void pausedChanged();
    void elapsedChanged();

protected:
    void tick() override;

private:
    void refresh();

    utils::FileWatcher m_watcher;
    bool m_running = false;
    bool m_paused = false;
    qint64 m_elapsed = 0;
};

} // namespace caelestia::shell::services
