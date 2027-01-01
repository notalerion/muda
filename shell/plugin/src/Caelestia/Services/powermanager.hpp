#pragma once

#include <qdbuscontext.h>
#include <qdbusmessage.h>
#include <qdbusservicewatcher.h>
#include <qdbusunixfiledescriptor.h>
#include <qhash.h>
#include <qobject.h>
#include <qqmlintegration.h>
#include <qrandom.h>
#include <qstring.h>
#include <qstringlist.h>
#include <qvariant.h>

#include <functional>

namespace caelestia::shell::services {

class PowerManagementServer;
class ScreenSaverServer;

// What logind and UPower know about sleep, the lid and who keeps the machine awake.
// Nothing polls; without these services everything reads as "not there".
class PowerManager : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(bool canSuspend MEMBER m_canSuspend NOTIFY abilitiesChanged)
    Q_PROPERTY(bool canHibernate MEMBER m_canHibernate NOTIFY abilitiesChanged)
    Q_PROPERTY(bool hasLid MEMBER m_hasLid NOTIFY lidChanged)
    Q_PROPERTY(bool lidClosed MEMBER m_lidClosed NOTIFY lidChanged)

    // [{ who, why, idle, sleep, since, cookie }]. since: ms since 1970, 0 when it was there before us.
    // cookie: only what was asked of one of our own two services below, never the same in both, 0 for a block of logind, which nobody but its owner can lift
    Q_PROPERTY(QVariantList inhibitors READ inhibitors NOTIFY inhibitorsChanged)

    // Buttons and lid are ours while this is true, otherwise logind acts on them itself
    Q_PROPERTY(bool handleButtons READ handleButtons WRITE setHandleButtons NOTIFY handleButtonsChanged)
    // logind waits for us (at most 5 s) before it sleeps while this is true
    Q_PROPERTY(bool delaySleep READ delaySleep WRITE setDelaySleep NOTIFY delaySleepChanged)
    Q_PROPERTY(bool locked READ locked WRITE setLocked NOTIFY lockedChanged)

public:
    explicit PowerManager(QObject* parent = nullptr);

    [[nodiscard]] QVariantList inhibitors() const;
    [[nodiscard]] bool handleButtons() const { return m_handleButtons; }
    void setHandleButtons(bool on);
    [[nodiscard]] bool delaySleep() const { return m_delaySleep; }
    void setDelaySleep(bool on);
    [[nodiscard]] bool locked() const;
    void setLocked(bool on);

    // Swap may have come or gone since the last look
    Q_INVOKABLE void refresh();

signals:
    void abilitiesChanged();
    void lidChanged();
    void inhibitorsChanged();
    void handleButtonsChanged();
    void delaySleepChanged();
    void lockedChanged();

private slots:
    void handleLoginChanged(const QString& iface, const QVariantMap& changed, const QStringList& invalidated);
    void handleUPowerChanged(const QString& iface, const QVariantMap& changed, const QStringList& invalidated);

private:
    void ask(const QDBusMessage& msg, const std::function<void(const QDBusMessage&)>& then);
    void readInhibitors();
    void readLid(const QVariantMap& props);
    void take(const QString& what, const QString& why, const QString& mode, const bool& wanted,
        QDBusUnixFileDescriptor& into);

    bool m_canSuspend = false;
    bool m_canHibernate = false;
    bool m_hasLid = false;
    bool m_lidClosed = false;
    bool m_handleButtons = false;
    bool m_delaySleep = false;
    QDBusUnixFileDescriptor m_buttonsFd;
    QDBusUnixFileDescriptor m_sleepFd;
    QVariantList m_loginInhibitors;
    bool m_loginRead = false;
    ScreenSaverServer* m_screenSaver;
    PowerManagementServer* m_powerManagement;
};

// What programs asked for under a name of ours on the session bus, each until it takes it back or ends
class HoldServer : public QObject, protected QDBusContext {
    Q_OBJECT

public:
    [[nodiscard]] QVariantList inhibitors() const;

signals:
    void inhibitorsChanged();

protected:
    HoldServer(bool keepsScreen, QObject* parent);

    void serve(const QStringList& names, const QStringList& paths);
    uint hold(const QString& application, const QString& reason);
    void release(uint cookie);
    [[nodiscard]] bool holds() const;

private:
    struct Entry {
        QString client;
        QString application;
        QString reason;
        qint64 since;
    };

    void drop(const QString& client);
    void dropIfGone(const QString& client);

    static uint numberNoEarlierShellGave() { return QRandomGenerator::global()->bounded(1u << 30); }

    static inline uint s_last = numberNoEarlierShellGave();

    const bool m_keepsScreen;
    QHash<uint, Entry> m_entries;
    QDBusServiceWatcher* m_clients;
};

// org.freedesktop.ScreenSaver: how video players, browsers and games ask for a screen that stays on
class ScreenSaverServer : public HoldServer {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.ScreenSaver")

public:
    explicit ScreenSaverServer(QObject* parent = nullptr);

    void setActive(bool on);

public slots:
    Q_SCRIPTABLE uint Inhibit(const QString& application, const QString& reason);
    Q_SCRIPTABLE void UnInhibit(uint cookie);
    Q_SCRIPTABLE bool GetActive() const { return m_active; }

signals:
    Q_SCRIPTABLE void ActiveChanged(bool active);

private:
    bool m_active = false;
};

// org.freedesktop.PowerManagement.Inhibit: how copies of KDE's libraries and downloads of browsers ask for no sleep;
// the screen may go dark
class PowerManagementServer : public HoldServer {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.PowerManagement.Inhibit")

public:
    explicit PowerManagementServer(QObject* parent = nullptr);

public slots:
    Q_SCRIPTABLE uint Inhibit(const QString& application, const QString& reason);
    Q_SCRIPTABLE void UnInhibit(uint cookie);
    Q_SCRIPTABLE bool HasInhibit() const;

signals:
    Q_SCRIPTABLE void HasInhibitChanged(bool has_inhibit);

private:
    bool m_told = false;
};

} // namespace caelestia::shell::services
