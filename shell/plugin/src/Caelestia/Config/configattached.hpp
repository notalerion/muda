#pragma once

#include <qqmlintegration.h>

#include "screenattached.hpp"

namespace caelestia::shell::config {

class Config : public ScreenAttached<Config> {
    Q_OBJECT
    Q_INTERFACES(QQmlParserStatus)
    QML_ELEMENT
    QML_UNCREATABLE("")
    QML_ATTACHED(Config)

    Q_PROPERTY(QString screen READ screen WRITE inheritScreen NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::AppearanceConfig* appearance READ appearance NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::GeneralConfig* general READ general NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::BackgroundConfig* background READ background NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::BarConfig* bar READ bar NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::BorderConfig* border READ border NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::DashboardConfig* dashboard READ dashboard NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::LauncherConfig* launcher READ launcher NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::LockConfig* lock READ lock NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::NexusConfig* nexus READ nexus NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::NotifsConfig* notifs READ notifs NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::OsdConfig* osd READ osd NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::ServiceConfig* services READ services NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::SessionConfig* session READ session NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::SidebarConfig* sidebar READ sidebar NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::UtilitiesConfig* utilities READ utilities NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::UserPaths* paths READ paths NOTIFY sourceChanged)

public:
    explicit Config(QObject* parent = nullptr);

    [[nodiscard]] const AppearanceConfig* appearance() const { return configFor("appearance")->appearance(); }
    [[nodiscard]] const GeneralConfig* general() const { return configFor("general")->general(); }
    [[nodiscard]] const BackgroundConfig* background() const { return configFor("background")->background(); }
    [[nodiscard]] const BarConfig* bar() const { return configFor("bar")->bar(); }
    [[nodiscard]] const BorderConfig* border() const { return configFor("border")->border(); }
    [[nodiscard]] const DashboardConfig* dashboard() const { return configFor("dashboard")->dashboard(); }
    [[nodiscard]] const LauncherConfig* launcher() const { return configFor("launcher")->launcher(); }
    [[nodiscard]] const LockConfig* lock() const { return configFor("lock")->lock(); }
    [[nodiscard]] const NexusConfig* nexus() const { return configFor("nexus")->nexus(); }
    [[nodiscard]] const NotifsConfig* notifs() const { return configFor("notifs")->notifs(); }
    [[nodiscard]] const OsdConfig* osd() const { return configFor("osd")->osd(); }
    [[nodiscard]] const ServiceConfig* services() const { return configFor("services")->services(); }
    [[nodiscard]] const SessionConfig* session() const { return configFor("session")->session(); }
    [[nodiscard]] const SidebarConfig* sidebar() const { return configFor("sidebar")->sidebar(); }
    [[nodiscard]] const UtilitiesConfig* utilities() const { return configFor("utilities")->utilities(); }
    [[nodiscard]] const UserPaths* paths() const { return configFor("paths")->paths(); }

    [[nodiscard]] Q_INVOKABLE static caelestia::shell::config::ConfigRoot* forScreen(const QString& screen);

signals:
    void sourceChanged();
};

} // namespace caelestia::shell::config
