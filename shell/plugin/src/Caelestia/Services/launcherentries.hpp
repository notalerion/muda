#pragma once

#include <qdbusmessage.h>
#include <qdbusservicewatcher.h>
#include <qhash.h>
#include <qobject.h>
#include <qqmlintegration.h>
#include <qstring.h>
#include <qtimer.h>
#include <qvariant.h>

#include <optional>

namespace caelestia::shell::services {

// What programs say about themselves to the bar: how far, how many, urgent.
// https://wiki.ubuntu.com/Unity/LauncherAPI#Low_level_DBus_API:_com.canonical.Unity.LauncherEntry
// From: https://github.com/KDE/plasma-desktop/blob/Plasma/6.0/applets/taskmanager/plugin/smartlaunchers/smartlauncherbackend.cpp
class LauncherEntries : public QObject {
    Q_OBJECT
    QML_ELEMENT

    // { desktop id in small letters: { progress: 0 to 1 or -1, count: 0 and more, or -1 when it never said one, urgent, busy } }
    Q_PROPERTY(QVariantMap entries READ entries NOTIFY entriesChanged)

public:
    explicit LauncherEntries(QObject* parent = nullptr);

    [[nodiscard]] QVariantMap entries() const { return m_entries; }

signals:
    void entriesChanged();
    // Something it was at did not come to a good end, or it was gone in the middle of it
    void broke(const QString& id);

private slots:
    void hear(const QDBusMessage& message);

private:
    struct Entry {
        int percent = 0;
        bool percentVisible = false;
        std::optional<int> count;
        bool countVisible = false;
        bool urgent = false;
        std::optional<int> running;
        int unfinished = 0;

        [[nodiscard]] bool isBusy() const;
    };
    using Program = QHash<QString, Entry>;

    void forget(const QString& sender);
    void forgetIfGone(const QString& sender);
    void publish();

    QHash<QString, Program> m_senders;
    QVariantMap m_entries;
    QDBusServiceWatcher m_watcher;
    QTimer m_soon;
};

} // namespace caelestia::shell::services
