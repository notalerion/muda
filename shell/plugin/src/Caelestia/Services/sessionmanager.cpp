#include "sessionmanager.hpp"

#include <qdbusargument.h>
#include <qdbusconnection.h>
#include <qdbuserror.h>
#include <qdbusmessage.h>
#include <qdbuspendingcall.h>
#include <qdbuspendingreply.h>
#include <qdbusreply.h>
#include <qloggingcategory.h>
#include <qprocess.h>
#include <qsocketnotifier.h>
#include <qset.h>
#include <qtimer.h>

#include <cstdint>
#include <ctime>
#include <limits>
#include <pwd.h>
#include <sys/timerfd.h>
#include <unistd.h>

#include "core/toaster.hpp"
#include "util/i18n.hpp"

namespace {

Q_LOGGING_CATEGORY(lcSessionManager, "caelestia.services.sessionmanager", QtInfoMsg)

} // namespace

namespace caelestia::shell::services {

using Qt::StringLiterals::operator""_L1;
using Qt::StringLiterals::operator""_s;
using util::i18n::mark;

namespace {

constexpr auto k_loginService = "org.freedesktop.login1"_L1;
constexpr auto k_loginPath = "/org/freedesktop/login1"_L1;
constexpr auto k_loginIface = "org.freedesktop.login1.Manager"_L1;
constexpr auto k_sessionIface = "org.freedesktop.login1.Session"_L1;
constexpr int k_lookTimeout = 1000;
constexpr int k_untilPasswordTyped = std::numeric_limits<int>::max();
constexpr auto k_timeService = "org.freedesktop.timedate1"_L1;
constexpr auto k_timePath = "/org/freedesktop/timedate1"_L1;
constexpr auto k_propertiesIface = "org.freedesktop.DBus.Properties"_L1;

// Never runs out; read() fails with ECANCELED once the clock is set: https://man7.org/linux/man-pages/man2/timerfd_create.2.html
bool armForClockChange(int fd) {
    itimerspec never{};
    never.it_value.tv_sec = std::numeric_limits<time_t>::max();
    return timerfd_settime(fd, TFD_TIMER_ABSTIME | TFD_TIMER_CANCEL_ON_SET, &never, nullptr) == 0;
}

QString calledName(uint uid, const QString& loginName) {
    const passwd* const entry = getpwuid(uid);
    const auto fullName = entry ? QString::fromUtf8(entry->pw_gecos).section(u',', 0, 0).trimmed() : QString();
    return fullName.isEmpty() ? loginName : fullName;
}

bool isClosing(const QDBusConnection& bus, const QString& sessionPath) {
    auto msg = QDBusMessage::createMethodCall(k_loginService, sessionPath, k_propertiesIface, u"Get"_s);
    msg.setArguments({ QString(k_sessionIface), u"State"_s });
    const QDBusReply<QDBusVariant> state = bus.call(msg, QDBus::Block, k_lookTimeout);
    return state.isValid() && state.value().variant().toString() == u"closing";
}

} // namespace

SessionManager::SessionManager(QObject* parent)
    : QObject(parent) {
    QObject::connect(this, &SessionManager::lockRequested, this, [this] {
        setLocked(true);
    });
    QObject::connect(this, &SessionManager::unlockRequested, this, [this] {
        setLocked(false);
    });
    watchClock();

    auto bus = getSystemBus();
    if (!bus)
        return;

    bool ok = bus->connect(
        k_loginService, k_loginPath, k_loginIface, u"PrepareForSleep"_s, this, SLOT(handlePrepareForSleep(bool)));
    if (!ok)
        qCWarning(lcSessionManager) << "Failed to connect to PrepareForSleep signal:" << bus->lastError().message();

    ok = bus->connect(
        k_timeService, k_timePath, k_propertiesIface, u"PropertiesChanged"_s, this, SIGNAL(clockChanged()));
    if (!ok)
        qCWarning(lcSessionManager) << "Failed to watch the time zone:" << bus->lastError().message();

    auto sessionMsg = QDBusMessage::createMethodCall(k_loginService, k_loginPath, k_loginIface, u"GetSession"_s);
    sessionMsg.setArguments({ u"auto"_s });
    const QDBusReply<QDBusObjectPath> sessionReply = bus->call(sessionMsg);
    if (!sessionReply.isValid()) {
        qCWarning(lcSessionManager) << "Failed to get session path:" << sessionReply.error().message();
        return;
    }
    m_sessionPath = sessionReply.value().path();

    ok = bus->connect(k_loginService, m_sessionPath, k_sessionIface, u"Lock"_s, this, SLOT(handleLockRequested()));
    if (!ok)
        qCWarning(lcSessionManager) << "Failed to connect to Lock signal:" << bus->lastError().message();

    ok = bus->connect(k_loginService, m_sessionPath, k_sessionIface, u"Unlock"_s, this, SLOT(handleUnlockRequested()));
    if (!ok)
        qCWarning(lcSessionManager) << "Failed to connect to Unlock signal:" << bus->lastError().message();
}

void SessionManager::watchClock() {
    const int fd = timerfd_create(CLOCK_REALTIME, TFD_NONBLOCK | TFD_CLOEXEC);
    if (fd < 0 || !armForClockChange(fd)) {
        qCWarning(lcSessionManager) << "Changes of the clock are not noticed";
        if (fd >= 0)
            close(fd);
        return;
    }

    auto* const notifier = new QSocketNotifier(fd, QSocketNotifier::Read, this);
    connect(notifier, &QSocketNotifier::activated, this, [this, fd, notifier] {
        std::uint64_t expirations = 0;
        [[maybe_unused]] const auto got = read(fd, &expirations, sizeof(expirations));
        if (!armForClockChange(fd))
            notifier->setEnabled(false);
        emit clockChanged();
    });
    connect(this, &QObject::destroyed, [fd] {
        close(fd);
    });
}

bool SessionManager::locked() const {
    return m_locked;
}

void SessionManager::setLocked(bool locked) {
    if (m_locked == locked)
        return;

    m_locked = locked;
    emit lockedChanged();
}

bool SessionManager::exec(const QStringList& command) {
    if (command.isEmpty()) {
        return false;
    }

    static const QHash<QString, void (SessionManager::*)(bool)> k_sleepCmds = {
        { u"suspend"_s, &SessionManager::suspend },
        { u"suspendthenhibernate"_s, &SessionManager::suspendThenHibernate },
        { u"hibernate"_s, &SessionManager::hibernate },
    };
    static const QHash<QString, void (SessionManager::*)()> k_cmds = {
        { u"logout"_s, &SessionManager::logout },
        { u"poweroff"_s, &SessionManager::poweroff },
        { u"reboot"_s, &SessionManager::reboot },
    };

    auto cmd = command.first();
    // Alias systemctl and loginctl to raw dbus calls (only match exact command)
    if ((cmd == u"systemctl" || cmd == u"loginctl") && command.size() == 2)
        cmd = command.at(1);
    if (cmd == u"loginctl" && command.size() == 3 && command.at(1) == u"terminate-user" && command.at(2).isEmpty())
        cmd = u"logout"_s; // Manual alias `loginctl terminate-user ''` -> logout

    // Normalise command
    cmd = cmd.remove(u'-').remove(u'_').toLower();

    if (const auto sleepPtr = k_sleepCmds.value(cmd, nullptr)) {
        (this->*sleepPtr)(true);
        return true;
    }

    const auto methodPtr = k_cmds.value(cmd, nullptr);
    if (methodPtr) {
        (this->*methodPtr)();
        return true;
    }

    return false;
}

void SessionManager::logout() {
    // Terminate also kills the helper of SDDM, which then never shows its login screen again. Let the
    // compositor end by itself; this shell ends with it, so the timer only fires when that did not work.
    if (qEnvironmentVariableIsSet("HYPRLAND_INSTANCE_SIGNATURE")
        && QProcess::startDetached(u"hyprctl"_s, { u"dispatch"_s, u"hl.dsp.exit()"_s })) {
        QTimer::singleShot(8000, this, [this] { callSession(u"Terminate"_s); });
        return;
    }
    callSession(u"Terminate"_s);
}

void SessionManager::suspend(bool interactive) {
    callManager(u"Suspend"_s, interactive);
}

void SessionManager::suspendThenHibernate(bool interactive) {
    if (queryHibernateAvailable()) {
        callManager(u"SuspendThenHibernate"_s, interactive);
    } else {
        // Fall back to suspend when no hibernate
        qCInfo(lcSessionManager) << "SuspendThenHibernate unavailable, falling back to suspend";
        callManager(u"Suspend"_s, interactive);
    }
}

void SessionManager::hibernate(bool interactive) {
    if (queryHibernateAvailable()) {
        callManager(u"Hibernate"_s, interactive);
    } else {
        qCWarning(lcSessionManager) << "Hibernate unavailable, ignoring hibernate request";

        Toaster::instance()->toast(mark(u"Hibernate failed"_s), mark(u"Enable hibernation to use this feature."_s),
            u"warning"_s, Toast::Type::Warning);
    }
}

void SessionManager::poweroff() {
    callEnd(u"PowerOff"_s);
}

void SessionManager::reboot() {
    callEnd(u"Reboot"_s);
}

QStringList SessionManager::othersSignedIn() {
    const auto bus = getSystemBus();
    if (!bus)
        return {};

    const auto reply = bus->call(
        QDBusMessage::createMethodCall(k_loginService, k_loginPath, k_loginIface, u"ListSessionsEx"_s), QDBus::Block, k_lookTimeout);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.signature() != u"a(sussussbto)") {
        qCWarning(lcSessionManager) << "Failed to list the sessions:" << reply.errorMessage();
        return {};
    }

    QStringList names;
    QSet<uint> seen{ getuid() };
    const auto sessions = reply.arguments().constFirst().value<QDBusArgument>();
    sessions.beginArray();
    while (!sessions.atEnd()) {
        QString id, user, seat, kind, tty;
        uint uid = 0, leader = 0;
        bool idle = false;
        qulonglong idleSince = 0;
        QDBusObjectPath path;
        sessions.beginStructure();
        sessions >> id >> uid >> user >> seat >> leader >> kind >> tty >> idle >> idleSince >> path;
        sessions.endStructure();
        if (seen.contains(uid) || !kind.startsWith(u"user") || isClosing(*bus, path.path()))
            continue;
        seen.insert(uid);
        names.append(calledName(uid, user));
    }
    sessions.endArray();
    return names;
}

std::optional<QDBusConnection> SessionManager::getSystemBus() {
    auto bus = QDBusConnection::systemBus();
    if (!bus.isConnected()) {
        qCWarning(lcSessionManager) << "Failed to connect to system bus:" << bus.lastError().message();
        return std::nullopt;
    }
    return bus;
}

bool SessionManager::queryHibernateAvailable() {
    auto bus = getSystemBus();
    if (!bus)
        return false;

    const auto hibernateMsg =
        QDBusMessage::createMethodCall(k_loginService, k_loginPath, k_loginIface, u"CanHibernate"_s);
    const QDBusReply<QString> hibernateReply = bus->call(hibernateMsg);
    if (!hibernateReply.isValid()) {
        qCWarning(lcSessionManager) << "Failed to query hibernate support:" << hibernateReply.error().message();
    } else {
        const auto state = hibernateReply.value();
        return state == u"yes" || state == u"challenge";
    }

    return false;
}

void SessionManager::call(const QString& path, const QString& iface, const QString& method, const QVariantList& args, int timeout) {
    auto bus = getSystemBus();
    if (!bus)
        return;

    auto msg = QDBusMessage::createMethodCall(k_loginService, path, iface, method);
    msg.setArguments(args);

    const auto* watcher = new QDBusPendingCallWatcher(bus->asyncCall(msg, timeout), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, method](QDBusPendingCallWatcher* self) {
        const QDBusPendingReply<> reply = *self;
        if (reply.isError()) {
            qCWarning(lcSessionManager) << "Call to" << method << "failed:" << reply.error().message();
            if (method.contains(u"Suspend"_s) || method == u"Hibernate")
                emit sleepRefused();
            if (method == u"PowerOff" || method == u"Reboot")
                emit endRefused();
        }
        self->deleteLater();
    });
    // NOLINTNEXTLINE(clang-analyzer-cplusplus.NewDeleteLeaks) watcher is parented and self-deletes
}

void SessionManager::callManager(const QString& method, bool interactive) {
    call(k_loginPath, k_loginIface, method, { interactive });
}

void SessionManager::callEnd(const QString& method) {
    call(k_loginPath, k_loginIface, method, { true }, k_untilPasswordTyped);
}

void SessionManager::callSession(const QString& method) {
    if (m_sessionPath.isEmpty()) {
        qCWarning(lcSessionManager) << "Cannot call" << method << "- no session path";
        return;
    }

    call(m_sessionPath, k_sessionIface, method);
}

void SessionManager::handlePrepareForSleep(bool sleep) {
    if (sleep) {
        emit aboutToSleep();
    } else {
        emit resumed();
    }
}

void SessionManager::handleLockRequested() {
    emit lockRequested();
}

void SessionManager::handleUnlockRequested() {
    emit unlockRequested();
}

} // namespace caelestia::shell::services
