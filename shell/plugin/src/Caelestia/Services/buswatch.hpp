#pragma once

#include <qdbusmessage.h>
#include <qobject.h>
#include <qqmlintegration.h>
#include <qqmlparserstatus.h>
#include <qstring.h>
#include <qstringlist.h>

namespace caelestia::shell::services {

// Hears signals of one service on the system bus, in place of a dbus-monitor or nmcli that runs beside the shell.
// Never starts the service, and polls nothing.
class BusWatch : public QObject, public QQmlParserStatus {
    Q_OBJECT
    QML_ELEMENT
    Q_INTERFACES(QQmlParserStatus)

    Q_PROPERTY(bool enabled MEMBER m_enabled NOTIFY enabledChanged)
    // These two are read once, when the element is ready. Without a service anybody on the bus is heard, for a sender
    // that has no name there: what comes is only a hint to look
    Q_PROPERTY(QString service MEMBER m_service NOTIFY serviceChanged)
    // "INTERFACE MEMBER [FIRST ARGUMENT]"
    Q_PROPERTY(QStringList matches MEMBER m_matches NOTIFY matchesChanged)
    // True until the bus has answered, so that nothing looks gone for a moment
    Q_PROPERTY(bool running READ running NOTIFY runningChanged)

public:
    explicit BusWatch(QObject* parent = nullptr);

    [[nodiscard]] bool running() const { return m_running; }

    void classBegin() override;
    void componentComplete() override;

signals:
    void enabledChanged();
    void serviceChanged();
    void matchesChanged();
    void runningChanged();
    // names: of the properties, when it is PropertiesChanged; for a StateChanged the path of its object, then its numbers
    void received(const QString& member, const QStringList& names);

private slots:
    void handle(const QDBusMessage& message);

private:
    void apply();
    void setRunning(bool running);

    bool m_enabled = true;
    bool m_complete = false;
    bool m_connected = false;
    bool m_running = true;
    QString m_service;
    QStringList m_matches;
};

} // namespace caelestia::shell::services
