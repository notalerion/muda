#include "networkusage.hpp"

#include <qbytearrayview.h>
#include <qfile.h>
#include <qtypes.h>

#include <array>
#include <charconv>
#include <system_error>

namespace caelestia::shell::services {

using Qt::StringLiterals::operator""_s;

NetworkUsage::NetworkUsage(QObject* parent)
    : TickingService(parent)
    , m_downloadBuffer(new CircularBuffer(this))
    , m_uploadBuffer(new CircularBuffer(this)) {
    m_downloadBuffer->setCapacity(m_historyLength + 1);
    m_uploadBuffer->setCapacity(m_historyLength + 1);
}

qreal NetworkUsage::downloadSpeed() const {
    return m_downloadSpeed;
}

qreal NetworkUsage::uploadSpeed() const {
    return m_uploadSpeed;
}

qreal NetworkUsage::downloadTotal() const {
    return m_downloadTotal;
}

qreal NetworkUsage::uploadTotal() const {
    return m_uploadTotal;
}

int NetworkUsage::historyLength() const {
    return m_historyLength;
}

CircularBuffer* NetworkUsage::downloadBuffer() const {
    return m_downloadBuffer;
}

CircularBuffer* NetworkUsage::uploadBuffer() const {
    return m_uploadBuffer;
}

void NetworkUsage::tick() {
    QFile f(u"/proc/net/dev"_s);
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text)) {
        return;
    }
    char buf[256];
    // Skip headers
    f.readLine(buf, sizeof(buf));
    f.readLine(buf, sizeof(buf));

    quint64 totalRx = 0;
    quint64 totalTx = 0;

    while (true) {
        const qint64 len = f.readLine(buf, sizeof(buf));
        if (len <= 0)
            break;
        const QByteArrayView line(buf, static_cast<qsizetype>(len));
        const qsizetype splitIdx = line.indexOf(':');
        if (splitIdx == -1) {
            continue;
        }
        const QByteArrayView iface = line.first(splitIdx).trimmed();
        if (iface == QByteArrayView("lo")) {
            continue; // Skip loopback interface
        }

        // Parse every counter through tx bytes to validate the row
        const char* pos = line.data() + splitIdx + 1;
        const char* const end = line.data() + line.size();

        std::array<unsigned long long, 9> fields{};
        bool valid = true;
        for (unsigned long long& field : fields) {
            while (pos < end && (*pos == ' ' || *pos == '\t'))
                ++pos;

            const auto [next, ec] = std::from_chars(pos, end, field);
            if (ec != std::errc{}) {
                valid = false;
                break;
            }
            pos = next;
        }

        if (!valid)
            continue;

        totalRx += static_cast<quint64>(fields[0]);
        totalTx += static_cast<quint64>(fields[8]);
    }
    f.close();

    if (!m_initialized) {
        m_prevRx = totalRx;
        m_prevTx = totalTx;
        m_timer.start();
        m_initialized = true;
        return;
    }

    const qreal elapsed = static_cast<qreal>(m_timer.restart()) / 1000.0;
    const quint64 rxDelta = totalRx >= m_prevRx ? totalRx - m_prevRx : 0;
    const quint64 txDelta = totalTx >= m_prevTx ? totalTx - m_prevTx : 0;

    m_prevRx = totalRx;
    m_prevTx = totalTx;

    const bool hadTraffic = rxDelta > 0 || txDelta > 0;
    const qreal newDown = elapsed > 0.0 ? static_cast<qreal>(rxDelta) / elapsed : m_downloadSpeed;
    const qreal newUp = elapsed > 0.0 ? static_cast<qreal>(txDelta) / elapsed : m_uploadSpeed;
    const bool speedChanged = newDown != m_downloadSpeed || newUp != m_uploadSpeed;

    if (elapsed > 0.0) {
        if (hadTraffic) {
            m_idleTicks = 0;
        } else {
            ++m_idleTicks;
        }
        // Stop pushing zeros once the entire rolling buffer is already filled with zeros.
        if (m_idleTicks <= m_historyLength + 1) {
            m_downloadBuffer->push(newDown);
            m_uploadBuffer->push(newUp);
        }
    }

    if (!hadTraffic && !speedChanged)
        return;

    m_downloadTotal += static_cast<qreal>(rxDelta);
    m_uploadTotal += static_cast<qreal>(txDelta);
    m_downloadSpeed = newDown;
    m_uploadSpeed = newUp;

    emit changed();
}

} // namespace caelestia::shell::services
