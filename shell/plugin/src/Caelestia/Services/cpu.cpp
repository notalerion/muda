#include "cpu.hpp"

#include <qfile.h>
#include <qregularexpression.h>

#include <charconv>
#include <cmath>
#include <system_error>

#include "sensorslib.hpp"

namespace caelestia::shell::services {

using Qt::StringLiterals::operator""_s;

Cpu::Cpu(QObject* parent)
    : TickingService(parent) {
    readNameOnce();
}

QString Cpu::name() const {
    return m_name;
}

qreal Cpu::percentage() const {
    return m_percentage;
}

qreal Cpu::temperature() const {
    return m_temperature;
}

void Cpu::tick() {
    if (!m_nameLoaded) {
        readNameOnce();
    }
    refreshPercentage();
    refreshTemperature();
}

void Cpu::readNameOnce() {
    QFile f(u"/proc/cpuinfo"_s);
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text)) {
        return;
    }
    char buf[256];
    QString rawName;
    while (f.readLine(buf, sizeof(buf)) > 0) {
        const QByteArrayView line(buf);
        if (line.startsWith("model name")) {
            const qsizetype colon = line.indexOf(':');
            if (colon >= 0) {
                rawName = QString::fromUtf8(line.sliced(colon + 1)).trimmed();
                break;
            }
        }
    }
    f.close();

    if (rawName.isEmpty()) {
        return;
    }

    const QString cleaned = cleanName(rawName);
    m_nameLoaded = true;
    if (cleaned == m_name) {
        return;
    }
    m_name = cleaned;
    emit nameChanged();
}

void Cpu::refreshPercentage() {
    QFile f(u"/proc/stat"_s);
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text)) {
        return;
    }
    char buf[256];
    const qint64 len = f.readLine(buf, sizeof(buf));
    f.close();
    if (len <= 4 || buf[0] != 'c' || buf[1] != 'p' || buf[2] != 'u' || buf[3] != ' ') {
        return;
    }

    const char* pos = buf + 4;
    const char* const end = buf + len;
    quint64 total = 0;
    quint64 idle = 0;
    for (int i = 1; i <= 7; ++i) {
        while (pos < end && *pos == ' ')
            ++pos;
        unsigned long long v = 0;
        const auto [next, ec] = std::from_chars(pos, end, v);
        if (ec != std::errc{})
            return;
        pos = next;
        total += static_cast<quint64>(v);
        if (i == 4 || i == 5)
            idle += static_cast<quint64>(v);
    }

    const quint64 totalDiff = total > m_lastTotal ? total - m_lastTotal : 0;
    const quint64 idleDiff = idle > m_lastIdle ? idle - m_lastIdle : 0;
    const qreal newPerc = totalDiff > 0 ? 1.0 - static_cast<qreal>(idleDiff) / static_cast<qreal>(totalDiff) : 0.0;

    m_lastTotal = total;
    m_lastIdle = idle;

    if (std::abs(newPerc - m_percentage) >= 0.002) {
        m_percentage = newPerc;
        emit percentageChanged();
    }
}

void Cpu::refreshTemperature() {
    const auto t = sensorslib::cpuPackageTemp();
    const qreal newTemp = t.value_or(0.0);
    if (std::abs(newTemp - m_temperature) >= 0.5) {
        m_temperature = newTemp;
        emit temperatureChanged();
    }
}

QString Cpu::cleanName(QString s) {
    static const QRegularExpression k_noise(
        u"\\(R\\)|\\(TM\\)|CPU|\\d+(?:th|nd|rd|st) Gen |Core |Processor"_s, QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression k_spaces(u"\\s+"_s);

    s.replace(k_noise, {});
    s.replace(k_spaces, u" "_s);
    return s.trimmed();
}

} // namespace caelestia::shell::services
