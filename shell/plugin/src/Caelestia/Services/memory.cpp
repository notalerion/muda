#include "memory.hpp"

#include <qbytearrayview.h>
#include <qfile.h>

#include <charconv>
#include <system_error>

namespace caelestia::shell::services {

using Qt::StringLiterals::operator""_s;

namespace {

bool parseMemLine(QByteArrayView line, QByteArrayView prefix, quint64& out) {
    if (!line.startsWith(prefix))
        return false;
    const char* pos = line.data() + prefix.size();
    const char* const end = line.data() + line.size();
    while (pos < end && *pos == ' ')
        ++pos;
    unsigned long long val = 0;
    const auto [_, ec] = std::from_chars(pos, end, val);
    if (ec != std::errc{})
        return false;
    out = static_cast<quint64>(val);
    return true;
}

} // namespace

Memory::Memory(QObject* parent)
    : TickingService(parent) {}

qreal Memory::used() const {
    return m_used;
}

qreal Memory::total() const {
    return m_total;
}

qreal Memory::percentage() const {
    return m_total > 0.0 ? m_used / m_total : 0.0;
}

void Memory::tick() {
    QFile f(u"/proc/meminfo"_s);
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text)) {
        return;
    }

    quint64 totalKib = 0;
    quint64 availKib = 0;
    bool gotTotal = false;
    bool gotAvail = false;
    char buf[128];
    while ((!gotTotal || !gotAvail) && f.readLine(buf, sizeof(buf)) > 0) {
        const QByteArrayView line(buf);
        if (!gotTotal && parseMemLine(line, "MemTotal:", totalKib))
            gotTotal = true;
        else if (!gotAvail && parseMemLine(line, "MemAvailable:", availKib))
            gotAvail = true;
    }
    f.close();

    if (!gotTotal || !gotAvail || totalKib == 0) {
        return;
    }
    const quint64 usedKib = totalKib > availKib ? totalKib - availKib : 0;
    const quint64 diff = usedKib > m_lastUsed ? usedKib - m_lastUsed : m_lastUsed - usedKib;

    // Ignore sub-8 MiB kernel page-cache noise when total memory is unchanged.
    if (totalKib == m_lastTotal && diff < 8192) {
        return;
    }
    m_lastTotal = totalKib;
    m_lastUsed = usedKib;
    m_total = static_cast<qreal>(totalKib);
    m_used = static_cast<qreal>(usedKib);
    emit changed();
}

} // namespace caelestia::shell::services
