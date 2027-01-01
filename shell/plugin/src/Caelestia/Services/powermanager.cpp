#include "powermanager.hpp"

#include <qdatetime.h>
#include <qdbusargument.h>
#include <qdbusconnection.h>
#include <qdbusconnectioninterface.h>
#include <qdbuspendingcall.h>
#include <qdbuspendingreply.h>
#include <qloggingcategory.h>

#include <algorithm>

namespace caelestia::shell::services {

using Qt::StringLiterals::operator""_s;

namespace {

Q_LOGGING_CATEGORY(lcPower, "caelestia.services.power", QtInfoMsg)

const auto k_login = u"org.freedesktop.login1"_s;
const auto k_loginPath = u"/org/freedesktop/login1"_s;
const auto k_loginIface = u"org.freedesktop.login1.Manager"_s;
const auto k_upower = u"org.freedesktop.UPower"_s;
const auto k_upowerPath = u"/org/freedesktop/UPower"_s;
const auto k_props = u"org.freedesktop.DBus.Properties"_s;
const auto k_changed = u"PropertiesChanged"_s;
constexpr int k_maxAsked = 64; // of one program, so that a broken one cannot fill the memory

QDBusMessage loginCall(const QString& method, const QVariantList& args = {}) {
    auto msg = QDBusMessage::createMethodCall(k_login, k_loginPath, k_loginIface, method);
    msg.setArguments(args);
    return msg;
}

} // namespace

PowerManager::PowerManager(QObject* parent)
    : QObject(parent)
    , m_screenSaver(new ScreenSaverServer(this))
    , m_powerManagement(new PowerManagementServer(this)) {
    connect(m_screenSaver, &ScreenSaverServer::inhibitorsChanged, this, &PowerManager::inhibitorsChanged);
    connect(m_powerManagement, &PowerManagementServer::inhibitorsChanged, this, &PowerManager::inhibitorsChanged);

    auto bus = QDBusConnection::systemBus();
    if (!bus.isConnected())
        return;

    bus.connect(k_login, k_loginPath, k_props, k_changed, this,
        SLOT(handleLoginChanged(QString, QVariantMap, QStringList)));
    bus.connect(k_upower, k_upowerPath, k_props, k_changed, this,
        SLOT(handleUPowerChanged(QString, QVariantMap, QStringList)));

    auto upower = QDBusMessage::createMethodCall(k_upower, k_upowerPath, k_props, u"GetAll"_s);
    upower.setArguments({ k_upower });
    ask(upower, [this](const QDBusMessage& reply) {
        readLid(qdbus_cast<QVariantMap>(reply.arguments().value(0)));
    });

    refresh();
    readInhibitors();
}

void PowerManager::ask(const QDBusMessage& msg, const std::function<void(const QDBusMessage&)>& then) {
    auto* watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [then, msg](QDBusPendingCallWatcher* self) {
        if (self->isError())
            qCInfo(lcPower) << msg.member() << "gave no answer:" << self->error().message();
        else
            then(self->reply());
        self->deleteLater();
    });
}

void PowerManager::refresh() {
    const auto able = [this](const QString& method, bool& into) {
        ask(loginCall(method), [this, &into](const QDBusMessage& reply) {
            const auto answer = reply.arguments().value(0).toString();
            const bool can = !answer.isEmpty() && answer != u"no" && answer != u"na";
            if (into != can) {
                into = can;
                emit abilitiesChanged();
            }
        });
    };
    able(u"CanSuspend"_s, m_canSuspend);
    able(u"CanHibernate"_s, m_canHibernate);
}

void PowerManager::handleLoginChanged(
    const QString& iface, const QVariantMap& changed, const QStringList& invalidated) {
    const auto blocked = u"BlockInhibited"_s;
    const auto count = u"NCurrentInhibitors"_s;
    if (iface == k_loginIface && (changed.contains(blocked) || invalidated.contains(blocked) ||
                                     changed.contains(count) || invalidated.contains(count)))
        readInhibitors();
}

void PowerManager::readInhibitors() {
    ask(loginCall(u"ListInhibitors"_s), [this](const QDBusMessage& reply) {
        QVariantList found;
        const auto list = reply.arguments().value(0).value<QDBusArgument>();
        list.beginArray();
        while (!list.atEnd()) {
            QString what, who, why, mode;
            uint uid = 0, pid = 0;
            list.beginStructure();
            list >> what >> who >> why >> mode >> uid >> pid;
            list.endStructure();
            const auto kinds = what.split(u':');
            const bool idle = kinds.contains(u"idle"_s);
            const bool sleep = kinds.contains(u"sleep"_s);
            if (!mode.startsWith(u"block") || !(idle || sleep))
                continue;
            QVariantMap hold{ { u"who"_s, who }, { u"why"_s, why }, { u"idle"_s, idle }, { u"sleep"_s, sleep },
                { u"pid"_s, pid }, { u"cookie"_s, 0u } };
            const auto known = std::ranges::find_if(m_loginInhibitors, [&hold](const QVariant& old) {
                auto same = old.toMap();
                same.remove(u"since"_s);
                return same == hold;
            });
            const qint64 seen = m_loginRead ? QDateTime::currentMSecsSinceEpoch() : 0;
            hold.insert(u"since"_s,
                known != m_loginInhibitors.end() ? known->toMap().value(u"since"_s) : QVariant::fromValue(seen));
            found.append(hold);
        }
        list.endArray();
        m_loginRead = true;
        if (found != m_loginInhibitors) {
            m_loginInhibitors = found;
            emit inhibitorsChanged();
        }
    });
}

QVariantList PowerManager::inhibitors() const {
    return m_loginInhibitors + m_screenSaver->inhibitors() + m_powerManagement->inhibitors();
}

void PowerManager::handleUPowerChanged(const QString& iface, const QVariantMap& changed, const QStringList&) {
    if (iface == k_upower)
        readLid(changed);
}

void PowerManager::readLid(const QVariantMap& props) {
    const bool present = props.value(u"LidIsPresent"_s, m_hasLid).toBool();
    const bool closed = props.value(u"LidIsClosed"_s, m_lidClosed).toBool();
    if (present == m_hasLid && closed == m_lidClosed)
        return;
    m_hasLid = present;
    m_lidClosed = closed;
    emit lidChanged();
}

void PowerManager::take(const QString& what, const QString& why, const QString& mode, const bool& wanted,
    QDBusUnixFileDescriptor& into) {
    if (into.isValid() || !QDBusConnection::systemBus().isConnected())
        return;
    ask(loginCall(u"Inhibit"_s, { what, u"muda"_s, why, mode }), [&wanted, &into](const QDBusMessage& reply) {
        // Not wanted any more, or a second answer: dropping the descriptor gives it back
        if (wanted && !into.isValid())
            into = qvariant_cast<QDBusUnixFileDescriptor>(reply.arguments().value(0));
    });
}

void PowerManager::setHandleButtons(bool on) {
    if (m_handleButtons == on)
        return;
    m_handleButtons = on;
    if (on)
        take(u"handle-power-key:handle-suspend-key:handle-hibernate-key:handle-lid-switch"_s,
            u"The settings of the desktop decide"_s, u"block"_s, m_handleButtons, m_buttonsFd);
    else
        m_buttonsFd = {};
    emit handleButtonsChanged();
}

void PowerManager::setDelaySleep(bool on) {
    if (m_delaySleep == on)
        return;
    m_delaySleep = on;
    if (on)
        take(u"sleep"_s, u"Lock the screen first"_s, u"delay"_s, m_delaySleep, m_sleepFd);
    else
        m_sleepFd = {};
    emit delaySleepChanged();
}

bool PowerManager::locked() const {
    return m_screenSaver->GetActive();
}

void PowerManager::setLocked(bool on) {
    if (locked() == on)
        return;
    m_screenSaver->setActive(on);
    emit lockedChanged();
}

HoldServer::HoldServer(bool keepsScreen, QObject* parent)
    : QObject(parent)
    , m_keepsScreen(keepsScreen)
    , m_clients(new QDBusServiceWatcher(this)) {
    m_clients->setConnection(QDBusConnection::sessionBus());
    m_clients->setWatchMode(QDBusServiceWatcher::WatchForUnregistration);
    connect(m_clients, &QDBusServiceWatcher::serviceUnregistered, this, &HoldServer::drop);
}

void HoldServer::serve(const QStringList& names, const QStringList& paths) {
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    // Somebody else may offer a name already; then programs ask there
    const auto ours = std::ranges::count_if(names, [&bus](const QString& name) {
        const bool got = bus.interface()->registerService(name).value() == QDBusConnectionInterface::ServiceRegistered;
        if (!got)
            qCInfo(lcPower) << name << "is offered by another program";
        return got;
    });
    if (ours == 0)
        return;
    for (const auto& path : paths)
        bus.registerObject(path, this, QDBusConnection::ExportScriptableSlots | QDBusConnection::ExportScriptableSignals);
}

uint HoldServer::hold(const QString& application, const QString& reason) {
    const auto client = message().service();
    const auto held = std::ranges::count_if(m_entries, [&client](const Entry& e) {
        return e.client == client;
    });
    if (held >= k_maxAsked) {
        sendErrorReply(QDBusError::LimitsExceeded, u"Too many requests"_s);
        return 0;
    }
    while (++s_last == 0 || m_entries.contains(s_last)) {
    }
    const uint cookie = s_last;
    m_entries.insert(cookie, { client, application.left(100), reason.left(200), QDateTime::currentMSecsSinceEpoch() });
    m_clients->addWatchedService(client);
    dropIfGone(client);
    emit inhibitorsChanged();
    return cookie;
}

void HoldServer::release(uint cookie) {
    const auto it = m_entries.constFind(cookie);
    if (it == m_entries.constEnd() || it->client != message().service())
        return;
    m_entries.erase(it);
    emit inhibitorsChanged();
}

bool HoldServer::holds() const {
    return !m_entries.isEmpty();
}

void HoldServer::dropIfGone(const QString& client) {
    const auto bus = u"org.freedesktop.DBus"_s;
    auto ask = QDBusMessage::createMethodCall(bus, u"/org/freedesktop/DBus"_s, bus, u"NameHasOwner"_s);
    ask.setArguments({ client });
    auto* const call = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(ask), this);
    connect(call, &QDBusPendingCallWatcher::finished, this, [this, call, client] {
        const QDBusPendingReply<bool> reply = *call;
        call->deleteLater();
        if (!reply.isError() && !reply.value())
            drop(client);
    });
}

void HoldServer::drop(const QString& client) {
    m_clients->removeWatchedService(client);
    if (m_entries.removeIf([&client](const auto& it) {
            return it->client == client;
        }) > 0)
        emit inhibitorsChanged();
}

QVariantList HoldServer::inhibitors() const {
    QVariantList list;
    auto keys = m_entries.keys();
    std::ranges::sort(keys);
    for (const auto key : std::as_const(keys)) {
        const auto& e = m_entries[key];
        list.append(QVariantMap{
            { u"who"_s, e.application }, { u"why"_s, e.reason }, { u"idle"_s, m_keepsScreen }, { u"sleep"_s, true },
            { u"since"_s, e.since }, { u"cookie"_s, key } });
    }
    return list;
}

ScreenSaverServer::ScreenSaverServer(QObject* parent)
    : HoldServer(true, parent) {
    serve({ u"org.freedesktop.ScreenSaver"_s }, { u"/org/freedesktop/ScreenSaver"_s, u"/ScreenSaver"_s });
}

uint ScreenSaverServer::Inhibit(const QString& application, const QString& reason) {
    return hold(application, reason);
}

void ScreenSaverServer::UnInhibit(uint cookie) {
    release(cookie);
}

void ScreenSaverServer::setActive(bool on) {
    if (m_active == on)
        return;
    m_active = on;
    emit ActiveChanged(on);
}

PowerManagementServer::PowerManagementServer(QObject* parent)
    : HoldServer(false, parent) {
    connect(this, &HoldServer::inhibitorsChanged, this, [this] {
        if (m_told == holds())
            return;
        m_told = holds();
        emit HasInhibitChanged(m_told);
    });
    // KDE asks the first name, browsers and VLC the second, all at the same path
    serve({ u"org.freedesktop.PowerManagement.Inhibit"_s, u"org.freedesktop.PowerManagement"_s },
        { u"/org/freedesktop/PowerManagement/Inhibit"_s });
}

uint PowerManagementServer::Inhibit(const QString& application, const QString& reason) {
    return hold(application, reason);
}

void PowerManagementServer::UnInhibit(uint cookie) {
    release(cookie);
}

bool PowerManagementServer::HasInhibit() const {
    return holds();
}

} // namespace caelestia::shell::services
