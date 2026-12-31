// Adapted from end-4/dots-hyprland (waffle/actionCenter/WaffleActionCenter.qml), GPL-3.0-only.
import QtQuick
import "../../../styles/windows"

WPanel {
    id: root

    slot: "quickSettings"
    keep: true
    edges: ["right", root.barAtBottom ? "bottom" : "top"]

    view: ActionCenterContent {
        services: root.services
        bus: root.bus
        screenName: root.screenName
        barAtBottom: root.barAtBottom
        customToggles: Array.isArray(root.tokens?.toggles) ? root.tokens.toggles : null
    }
}
