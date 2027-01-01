#include "recorder.hpp"

#include <caelestia/record/record.hpp>

namespace caelestia::shell::services {

namespace {

constexpr int k_tickMs = 1000;

} // namespace

Recorder::Recorder(QObject* parent)
    : TickingService(k_tickMs, parent)
    , m_watcher(record::statePath()) {
    QObject::connect(&m_watcher, &utils::FileWatcher::changed, this, &Recorder::refresh);

    refresh();
}

bool Recorder::running() const {
    return m_running;
}

bool Recorder::paused() const {
    return m_paused;
}

qint64 Recorder::elapsed() const {
    return m_elapsed;
}

void Recorder::tick() {
    refresh();
}

void Recorder::refresh() {
    const auto state = record::state();
    const auto elapsed = state.elapsedMs / k_tickMs;

    // Tick just after each second boundary
    applyInterval(k_tickMs - static_cast<int>(state.elapsedMs % k_tickMs));

    if (state.running != m_running) {
        m_running = state.running;
        emit runningChanged();
    }
    if (state.paused != m_paused) {
        m_paused = state.paused;
        emit pausedChanged();
    }
    if (elapsed != m_elapsed) {
        m_elapsed = elapsed;
        emit elapsedChanged();
    }
}

} // namespace caelestia::shell::services
