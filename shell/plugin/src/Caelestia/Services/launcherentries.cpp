// From: smartlauncherbackend.cpp of KDE plasma-desktop, launcherAPI.js of dash-to-dock: what is heard and the name that is held
#include "launcherentries.hpp"

#include <qdbusargument.h>
#include <qdbusconnection.h>
#include <qdbuspendingcall.h>
#include <qdbuspendingreply.h>
#include <qset.h>

#include <algorithm>
#include <cmath>

namespace caelestia::shell::services {

using Qt::StringLiterals::operator""_s;

namespace {

constexpr int k_mostSenders = 64;
constexpr int k_mostOfOneSender = 8;
constexpr int k_longestId = 200;
constexpr int k_highestCount = 9999;
constexpr int k_restBetweenChanges = 200;

const auto k_bus = u"org.freedesktop.DBus"_s;
const auto k_busPath = u"/org/freedesktop/DBus"_s;

QString desktopId(QString uri) {
    if (uri.size() > k_longestId)
        return {};
    uri = uri.toLower();
    if (uri.startsWith(u"application://"_s))
        uri.remove(0, 14);
    if (uri.endsWith(u".desktop"_s))
        uri.chop(8);
    return uri;
}

std::optional<int> percentOf(const QVariant& value) {
    bool ok = false;
    const double far = value.toDouble(&ok);
    if (!ok || !std::isfinite(far) || far < 0 || far > 1)
        return {};
    return static_cast<int>(std::floor(far * 100));
}

std::optional<int> countOf(const QVariant& value) {
    bool ok = false;
    const qint64 count = value.toLongLong(&ok);
    if (!ok || count < 0)
        return {};
    return static_cast<int>(std::min<qint64>(count, k_highestCount));
}

} // namespace

// Only our Files says how many things it is at: its bar stays after a fault, until somebody looks
bool LauncherEntries::Entry::isBusy() const {
    return running ? *running > 0 : percentVisible && percent < 100 && !urgent;
}

LauncherEntries::LauncherEntries(QObject* parent)
    : QObject(parent) {
    m_soon.setSingleShot(true);
    m_soon.setInterval(k_restBetweenChanges);
    connect(&m_soon, &QTimer::timeout, this, &LauncherEntries::publish);

    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    m_watcher.setConnection(bus);
    m_watcher.setWatchMode(QDBusServiceWatcher::WatchForUnregistration);
    connect(&m_watcher, &QDBusServiceWatcher::serviceUnregistered, this, &LauncherEntries::forget);
    bus.connect({}, {}, u"com.canonical.Unity.LauncherEntry"_s, u"Update"_s, this, SLOT(hear(QDBusMessage)));

    // Electron says nothing while nobody has this name. 5: another may take it over, and we do not queue for it
    auto name = QDBusMessage::createMethodCall(k_bus, k_busPath, k_bus, u"RequestName"_s);
    name.setArguments({ u"com.canonical.Unity"_s, 5U });
    bus.asyncCall(name);
}

QVariantMap LauncherEntries::entries() const {
    return m_entries;
}

void LauncherEntries::hear(const QDBusMessage& message) {
    if (message.signature() != u"sa{sv}"_s)
        return;
    const auto args = message.arguments();
    const auto id = desktopId(args.value(0).toString());
    const auto sender = message.service();
    if (id.isEmpty() || sender.isEmpty())
        return;

    const bool isNew = !m_senders.contains(sender);
    if (isNew && m_senders.size() >= k_mostSenders)
        return;
    auto& program = m_senders[sender];
    if (!program.contains(id) && program.size() >= k_mostOfOneSender)
        return;

    auto& entry = program[id];
    const auto said = qdbus_cast<QVariantMap>(args.value(1));
    if (const auto percent = percentOf(said.value(u"progress"_s)))
        entry.percent = *percent;
    if (const auto count = countOf(said.value(u"count"_s)))
        entry.count = count;
    entry.percentVisible = said.value(u"progress-visible"_s, entry.percentVisible).toBool();
    entry.countVisible = said.value(u"count-visible"_s, entry.countVisible).toBool();
    entry.urgent = said.value(u"urgent"_s, entry.urgent).toBool();

    if (const auto running = countOf(said.value(u"muda-running"_s)))
        entry.running = running;
    const int unfinished = countOf(said.value(u"muda-unfinished"_s)).value_or(0);
    const bool stoppedShort = unfinished > entry.unfinished;
    entry.unfinished = unfinished;

    if (isNew) {
        m_watcher.addWatchedService(sender);
        forgetIfGone(sender);
    }
    if (!m_soon.isActive())
        m_soon.start();
    if (stoppedShort)
        emit broke(id);
}

// It may have ended before the watcher stood
void LauncherEntries::forgetIfGone(const QString& sender) {
    auto ask = QDBusMessage::createMethodCall(k_bus, k_busPath, k_bus, u"NameHasOwner"_s);
    ask.setArguments({ sender });
    auto* const call = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(ask), this);
    connect(call, &QDBusPendingCallWatcher::finished, this, [this, call, sender] {
        const QDBusPendingReply<bool> reply = *call;
        call->deleteLater();
        if (reply.isError() || !reply.value())
            forget(sender);
    });
}

void LauncherEntries::forget(const QString& sender) {
    m_watcher.removeWatchedService(sender);
    const auto gone = m_senders.take(sender);
    if (gone.isEmpty())
        return;
    if (!m_soon.isActive())
        m_soon.start();
    for (auto it = gone.cbegin(); it != gone.cend(); ++it) {
        if (it->isBusy())
            emit broke(it.key());
    }
}

void LauncherEntries::publish() {
    Program all;
    QSet<QString> busy;
    for (const auto& program : std::as_const(m_senders)) {
        for (auto it = program.cbegin(); it != program.cend(); ++it) {
            const auto& one = it.value();
            auto& sum = all[it.key()];
            if (one.isBusy())
                busy.insert(it.key());
            if (one.percentVisible && one.percent < 100) {
                sum.percent = sum.percentVisible ? std::min(sum.percent, one.percent) : one.percent;
                sum.percentVisible = true;
            }
            if (one.count)
                sum.count = std::max(sum.count.value_or(0), one.countVisible ? *one.count : 0);
            sum.urgent = sum.urgent || one.urgent;
        }
    }

    QVariantMap next;
    for (auto it = all.cbegin(); it != all.cend(); ++it) {
        next.insert(it.key(), QVariantMap{
                                  { u"progress"_s, it->percentVisible ? it->percent / 100.0 : -1.0 },
                                  { u"count"_s, it->count.value_or(-1) },
                                  { u"urgent"_s, it->urgent },
                                  { u"busy"_s, busy.contains(it.key()) },
                              });
    }
    if (next == m_entries)
        return;
    m_entries = next;
    emit entriesChanged();
}

} // namespace caelestia::shell::services
