// Adapted from end-4/dots-hyprland (waffle/onScreenDisplay/WaffleOSD.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.pieces
import "../../../styles/windows"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0

    readonly property bool barAtBottom: root.services?.taskbar?.get("place") === "top" ? false : root.tokens?.barAtBottom !== undefined ? Boolean(root.tokens.barAtBottom) : true

    function syncTheme(): void {
        Looks.sync(root.tokens, root.services, root.bus);
    }

    Component.onCompleted: root.syncTheme()
    onTokensChanged: root.syncTheme()

    visible: shown.standing
    color: "transparent"
    exclusiveZone: 0

    WlrLayershell.namespace: "muda-proto-osd-windows"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Normal
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        top: !root.barAtBottom
        bottom: root.barAtBottom
    }

    mask: Region {
        item: osdLoader
    }

    implicitWidth: Math.max(1, osdLoader.implicitWidth)
    implicitHeight: Math.max(1, osdLoader.implicitHeight)

    Connections {
        target: root.services?.profile ?? null

        function onModeChanged(): void {
            root.syncTheme();
        }
    }

    ValueShown {
        id: shown

        services: root.services
        bus: root.bus
        screenName: root.screen?.name ?? ""
        committed: root.committed
        kinds: ["volume", "brightness", "caps", "num", "touchpad"]
        time: Number(root.tokens?.osdTimeout ?? 2000)
        leaveTime: Motion.panelOut + 13
    }

    Loader {
        id: osdLoader

        anchors.fill: parent
        active: shown.standing
        sourceComponent: OSDValue {
            iconName: shown.kind === "touchpad" ? "touchpad" : shown.kind === "caps" ? "keyboard-shift" : shown.kind === "num" ? "keyboard" : shown.kind === "brightness" ? "weather-sunny" : WIcons.volumeIcon
            iconFilled: shown.isLock && shown.lockOn
            words: shown.back === "" ? shown.words : `${shown.words}. ${shown.back}`
            value: shown.value
            loudest: shown.loudest
            showNumber: shown.kind !== "brightness" && !shown.isLock
            barAtBottom: root.barAtBottom
            leaving: !shown.shown
        }
    }
}
