pragma ComponentBehavior: Bound

import Caelestia.I18n
import qs.modules.nexus.common
import qs.profiles.services

RowsPage {
    id: root

    // hypr/hyprland/desktops.lua
    readonly property var ways: [
        { text: Tr.tr("Own workspaces on each"), value: "separate" },
        { text: Tr.tr("All together"), value: "linked" },
        { text: Tr.tr("One list for all"), value: "shared" },
        { text: Tr.tr("Only the main one changes"), value: "main" }
    ]

    title: Tr.tr("Workspaces")

    MultitaskingService {
        id: multitasking
    }

    SettingRows {
        first: true
        table: [
            // TRANSLATORS: the number of workspaces shown on the bar
            { text: Tr.trCtx("Shown", "bar workspaces"), about: Tr.tr("Number of workspaces displayed"), key: "bar.workspaces.shown", from: 1, to: 20 },
            { text: Tr.trCtx("Active indicator", "bar workspaces"), key: "bar.workspaces.activeIndicator" },
            { text: Tr.trCtx("Active trail", "bar workspaces"), key: "bar.workspaces.activeTrail" },
            { text: Tr.trCtx("Occupied background", "bar workspaces"), key: "bar.workspaces.occupiedBg" },
            { text: Tr.trCtx("Show unoccupied", "bar workspaces"), about: Tr.tr("Show workspaces that are inactive and empty"), key: "bar.workspaces.showUnoccupied" },
            { text: Tr.trCtx("Per monitor", "bar workspaces"), about: Tr.tr("Hide workspaces not on the current monitor"), key: "bar.workspaces.perMonitor" },
            { text: Tr.tr("With several monitors"), about: Tr.tr("How the monitors share the workspaces"), choices: root.ways, get: () => multitasking.get("desktops"), set: way => multitasking.set("desktops", way) },
            { text: Tr.trCtx("Show windows", "bar workspaces"), about: Tr.tr("Show icons of open windows on each workspace"), key: "bar.workspaces.showWindows" },
            { text: Tr.trCtx("Windows on special workspaces", "bar workspaces"), key: "bar.workspaces.showWindowsOnSpecialWorkspaces" },
            // TRANSLATORS: maximum number of window icons shown per workspace
            { text: Tr.trCtx("Max window icons", "bar workspaces"), key: "bar.workspaces.maxWindowIcons", from: 0, to: 20 }
        ]
    }
}
