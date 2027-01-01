#pragma once

#include <qdbusconnection.h>
#include <qobject.h>
#include <qqmlintegration.h>
#include <qstring.h>
#include <qstringlist.h>
#include <qvariant.h>

#include <optional>

namespace caelestia::shell::services {

class SessionManager : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(bool locked READ locked WRITE setLocked NOTIFY lockedChanged)
    // The compositor has covered every output; only then may the machine sleep
    Q_PROPERTY(bool secure MEMBER m_secure NOTIFY secureChanged)

public:
    explicit SessionManager(QObject* parent = nullptr);

    [[nodiscard]] bool locked() const { return m_locked; }
    void setLocked(bool locked);

    Q_INVOKABLE void logout();
    // Not interactive: refused without a password prompt when something keeps the machine awake
    Q_INVOKABLE void suspend(bool interactive = true);
    Q_INVOKABLE void suspendThenHibernate(bool interactive = true);
    Q_INVOKABLE void hibernate(bool interactive = true);
    Q_INVOKABLE void poweroff();
    Q_INVOKABLE void reboot();
    // Names of the other people with an open session; not the sign-in screen, services or one's own second session
    Q_INVOKABLE [[nodiscard]] static QStringList othersSignedIn();

    Q_INVOKABLE bool exec(const QStringList& command);

signals:
    void lockedChanged();
    void secureChanged();
    void sleepRefused();
    void endRefused();
    void aboutToSleep();
    void resumed();
    // The clock was set or the time zone changed, not merely gone on
    void clockChanged();
    void lockRequested();
    void unlockRequested();

private slots:
    void handlePrepareForSleep(bool sleep);
    void handleLockRequested();
    void handleUnlockRequested();

private:
    [[nodiscard]] static std::optional<QDBusConnection> getSystemBus();
    [[nodiscard]] static bool queryHibernateAvailable();
    void call(const QString& path, const QString& iface, const QString& method, const QVariantList& args = {},
        int timeout = -1);
    void callManager(const QString& method, bool interactive = true);
    void callEnd(const QString& method);
    void callSession(const QString& method);
    void watchClock();

    bool m_locked = false;
    bool m_secure = false;
    QString m_sessionPath;
};

} // namespace caelestia::shell::services
