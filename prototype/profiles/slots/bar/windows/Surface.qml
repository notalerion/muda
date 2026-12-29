// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/WaffleBar.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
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
    readonly property bool mustMap: true
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int thickness: Number(root.tokens?.thickness ?? 48)
    readonly property bool barAtBottom: root.tokens?.bottom !== false
    readonly property var options: root.services?.taskbar ?? null
    readonly property bool mainBar: (root.options?.mainScreen ?? root.screenName) === root.screenName
    // Off on this screen: the window stays, one clear line without content
    readonly property bool shown: root.mainBar || root.options?.get("allScreens") !== false
    readonly property bool autoHide: Boolean(root.options?.get("autoHide"))
    readonly property bool wanted: pointer.hovered || root.openSlot !== "" || content.busy
    property bool away: false
    readonly property int reportedExclusiveZone: root.committed && root.shown && !root.autoHide ? root.thickness : 0
    readonly property string screenName: root.screen ? root.screen.name : ""

    property string openSlot: ""

    function syncStyle(): void {
        Looks.sync(root.tokens, root.services, root.bus);
    }

    Component.onCompleted: root.syncStyle()
    Component.onDestruction: {
        const activeName = String(root.services?.profile?.name ?? "");
        if (activeName !== "windows")
            Looks.sync(null, null, null);
    }
    onWantedChanged: {
        if (root.wanted)
            root.away = false;
    }
    onAutoHideChanged: root.away = false

    Timer {
        running: root.autoHide && !root.wanted && !root.away
        interval: 500
        onTriggered: root.away = true
    }
    onTokensChanged: root.syncStyle()

    Connections {
        target: root.services?.profile ?? null

        function onModeChanged(): void {
            root.syncStyle();
        }
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (screenName !== "" && screenName !== root.screenName)
                return;
            if (isOpen)
                root.openSlot = slot;
            else if (root.openSlot === slot)
                root.openSlot = "";
        }
    }

    visible: root.committed
    color: "transparent"
    implicitHeight: root.shown ? root.thickness : 1
    // Hidden, only the last line at the edge brings it back
    mask: Region {
        y: root.away && root.barAtBottom ? root.height - 2 : 0
        width: root.shown ? root.width : 0
        height: !root.shown ? 0 : root.away ? 2 : root.height
    }

    anchors {
        left: true
        right: true
        bottom: root.barAtBottom
        top: !root.barAtBottom
    }

    WlrLayershell.namespace: "muda-proto-bar-windows"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Normal
    WlrLayershell.exclusiveZone: root.reportedExclusiveZone

    HoverHandler {
        id: pointer
    }

    BarContent {
        id: content

        width: root.width
        height: root.thickness
        visible: root.shown
        mainBar: root.mainBar
        y: !root.away ? 0 : root.barAtBottom ? root.thickness : -root.thickness

        Behavior on y {
            NumberAnimation {
                duration: root.away ? 167 : 250
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.away ? [1, 0, 1, 1, 1, 1] : [0, 0, 0, 1, 1, 1]
            }
        }

        tokens: root.tokens
        services: root.services
        bus: root.bus
        screenName: root.screenName
        openSlot: root.openSlot
    }
}
