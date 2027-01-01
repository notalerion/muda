pragma ComponentBehavior: Bound

import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

RowsPage {
    id: root

    title: Tr.tr("Taskbar")

    SettingRows {
        first: true
        title: Tr.tr("Behaviour")
        table: [
            { text: Tr.tr("Persistent"), about: Tr.tr("Keep the bar visible at all times"), key: "bar.persistent" },
            { text: Tr.tr("Show on hover"), about: Tr.tr("Reveal the bar when the cursor reaches the screen edge"), key: "bar.showOnHover" },
            { text: Tr.tr("Drag threshold"), about: Tr.tr("Pixels dragged before the bar reveals"), key: "bar.dragThreshold", from: 0, to: 200, step: 5 }
        ]
    }

    SettingRows {
        title: Tr.tr("Components")
        nState: root.nState
        table: [
            { icon: "workspaces", text: Tr.tr("Workspaces"), about: Tr.tr("Indicators, window icons"), page: "panels/taskbar/BarWorkspaces.qml" },
            { icon: "web_asset", text: Tr.tr("Active window"), about: Tr.tr("Title display, popout"), page: "panels/taskbar/BarActiveWindow.qml" },
            { icon: "widgets", text: Tr.tr("Tray"), about: Tr.tr("System tray icons"), page: "panels/taskbar/BarTray.qml" },
            { icon: "signal_cellular_alt", text: Tr.tr("Status icons"), about: Tr.tr("Visible indicators"), page: "panels/taskbar/BarStatusIcons.qml" },
            { icon: "schedule", text: Tr.tr("Clock"), about: Tr.tr("Date, icon, background"), page: "panels/taskbar/BarClock.qml" }
        ]
    }

    Group {
        first: true

        ToggleRow {
            id: programs

            text: Tr.tr("Running programs")
            subtext: Tr.tr("Show them in the bar; point at one to see its windows")
            checked: Boolean(SettingsKit.services?.taskbar.get("programs"))
            onToggled: SettingsKit.services.taskbar.set("programs", checked)
        }

        ToggleRow {
            visible: programs.checked
            text: Tr.tr("Only this workspace")
            subtext: Tr.tr("Leave out programs whose windows are on another one")
            checked: SettingsKit.services?.multitasking.get("taskbarWindows") === "current"
            onToggled: SettingsKit.services.multitasking.set("taskbarWindows", checked ? "current" : "all")
        }
    }

    SettingRows {
        title: Tr.tr("Scroll actions")
        table: [
            { text: Tr.tr("Workspaces"), about: Tr.tr("Scroll over the workspace indicator to switch workspaces"), key: "bar.scrollActions.workspaces" },
            { text: Tr.tr("Volume"), about: Tr.tr("Scroll on the top half of the bar to adjust volume"), key: "bar.scrollActions.volume" },
            { text: Tr.tr("Brightness"), about: Tr.tr("Scroll on the bottom half of the bar to adjust brightness"), key: "bar.scrollActions.brightness" }
        ]
    }
}
