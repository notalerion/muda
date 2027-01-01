import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus.common

RowsPage {
    id: root

    function stateOf(enabled: bool): string {
        return enabled ? Tr.trCtx("Enabled", "panel status") : Tr.trCtx("Disabled", "panel status");
    }

    function barState(): string {
        return root.Config.bar.persistent ? Tr.tr("Always visible") : root.Config.bar.showOnHover ? Tr.tr("Reveal on hover") : Tr.tr("Reveal on drag");
    }

    title: Tr.tr("Panels")

    SettingRows {
        first: true
        nState: root.nState
        table: [
            { icon: "dashboard", text: Tr.tr("Dashboard"), about: () => root.stateOf(root.Config.dashboard.enabled), page: "panels/DashboardPanel.qml" },
            { icon: "dock_to_bottom", text: Tr.tr("Taskbar"), about: root.barState, page: "panels/TaskbarPanel.qml" },
            { icon: "apps", text: Tr.tr("Launcher"), about: () => root.stateOf(root.Config.launcher.enabled), page: "panels/LauncherPanel.qml" },
            { icon: "dock_to_right", text: Tr.tr("Sidebar"), about: () => root.stateOf(root.Config.sidebar.enabled), page: "panels/SidebarPanel.qml" },
            { icon: "construction", text: Tr.tr("Utilities"), about: () => root.stateOf(root.Config.utilities.enabled), page: "panels/UtilitiesPanel.qml" },
            { icon: "tune", text: Tr.tr("OSD"), about: () => root.stateOf(root.Config.osd.enabled), page: "panels/OsdPanel.qml" }
        ]
    }
}
