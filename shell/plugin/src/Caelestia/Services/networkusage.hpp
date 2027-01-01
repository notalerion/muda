#pragma once

#include <qelapsedtimer.h>
#include <qqmlintegration.h>

#include "core/circularbuffer.hpp"
#include "tickingservice.hpp"

namespace caelestia::shell::services {

class NetworkUsage : public TickingService {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(qreal downloadSpeed READ downloadSpeed NOTIFY changed)
    Q_PROPERTY(qreal uploadSpeed READ uploadSpeed NOTIFY changed)
    Q_PROPERTY(qreal downloadTotal READ downloadTotal NOTIFY changed)
    Q_PROPERTY(qreal uploadTotal READ uploadTotal NOTIFY changed)
    Q_PROPERTY(int historyLength READ historyLength CONSTANT)

    Q_PROPERTY(caelestia::shell::CircularBuffer* downloadBuffer READ downloadBuffer CONSTANT)
    Q_PROPERTY(caelestia::shell::CircularBuffer* uploadBuffer READ uploadBuffer CONSTANT)

public:
    explicit NetworkUsage(QObject* parent = nullptr);

    [[nodiscard]] qreal downloadSpeed() const { return m_downloadSpeed; }
    [[nodiscard]] qreal uploadSpeed() const { return m_uploadSpeed; }
    [[nodiscard]] qreal downloadTotal() const { return m_downloadTotal; }
    [[nodiscard]] qreal uploadTotal() const { return m_uploadTotal; }
    [[nodiscard]] int historyLength() const { return m_historyLength; }

    [[nodiscard]] CircularBuffer* downloadBuffer() const { return m_downloadBuffer; }
    [[nodiscard]] CircularBuffer* uploadBuffer() const { return m_uploadBuffer; }

signals:
    void changed();

protected:
    void tick() override;

private:
    qreal m_downloadSpeed = 0.0;
    qreal m_uploadSpeed = 0.0;
    qreal m_downloadTotal = 0.0;
    qreal m_uploadTotal = 0.0;
    int m_historyLength = 30;

    CircularBuffer* m_downloadBuffer = nullptr;
    CircularBuffer* m_uploadBuffer = nullptr;

    quint64 m_prevRx = 0;
    quint64 m_prevTx = 0;
    int m_idleTicks = 0;
    bool m_initialized = false;
    QElapsedTimer m_timer;
};

} // namespace caelestia::shell::services
