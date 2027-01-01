// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/WaffleBar.qml), GPL-3.0.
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
    readonly property bool mustMap: true
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property var options: root.services?.taskbar ?? null
    readonly property int thickness: ({ small: 36, large: 60 })[root.options?.get("height")] ?? Number(root.tokens?.thickness ?? 48)
    readonly property bool barAtBottom: root.options?.get("place") !== "top" && root.tokens?.bottom !== false
    // Floating: this far from the edges of the screen
    readonly property int gap: (root.options?.get("shape") ?? "full") === "full" ? 0 : root.options.get("margin")
    readonly property int outerSize: root.thickness + root.gap
    readonly property var look: root.options?.lookFor(root.screenName, root.openSlot, Looks.batterySaver) ?? null
    // Light or dark parts on this bar; its buttons ask the window
    readonly property bool dark: root.options?.darkOn(root.screenName, root.look, Looks.dark) ?? Looks.dark
    readonly property bool mainBar: (root.options?.mainScreen ?? root.screenName) === root.screenName
    // Off on this screen: the window stays, one clear line without content
    readonly property bool shown: (root.options?.showsOn(root.screenName) ?? true)
        && (root.mainBar || root.options?.get("allScreens") !== false)
    readonly property bool autoHide: Boolean(root.options?.get("autoHide"))
        || (Boolean(root.options?.get("autoHideMaximised")) && root.options.maximisedOn(root.screenName))
    readonly property bool wanted: pointer.hovered || drags.containsDrag || root.openSlot !== "" || Boolean(root.content?.busy)
    property bool away: false
    readonly property int reportedExclusiveZone: root.committed && root.shown && !root.autoHide ? root.outerSize : 0
    readonly property string screenName: root.screen ? root.screen.name : ""

    property string openSlot: ""
    readonly property BarContent content: place.item as BarContent

    function syncStyle(): void {
        Looks.sync(root.tokens, root.services, root.bus);
    }

    readonly property string shownLook: root.committed && root.shown ? root.look?.look ?? "" : ""

    onShownLookChanged: root.options?.report(root.screenName, root.shownLook)
    Component.onCompleted: root.syncStyle()
    Component.onDestruction: {
        root.options?.report(root.screenName, "");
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
    implicitHeight: root.shown ? root.outerSize : 1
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
    WlrLayershell.keyboardFocus: root.content?.byKeys ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    HoverHandler {
        id: pointer
    }

    DragHold {
        id: drags

        anchors.fill: parent
    }

    Loader {
        id: place

        x: root.gap
        y: root.away ? (root.barAtBottom ? root.outerSize : -root.outerSize) : root.barAtBottom ? 0 : root.gap
        width: root.width - root.gap * 2
        height: root.thickness
        focus: true
        active: root.shown

        Behavior on y {
            enabled: root.autoHide || root.away

            Move {
                duration: root.away ? Motion.panelOut : Motion.panelIn
                curve: root.away ? Motion.exit : Motion.enter
            }
        }

        sourceComponent: BarContent {
            tokens: root.tokens
            services: root.services
            bus: root.bus
            screenName: root.screenName
            openSlot: root.openSlot
            look: root.look
            barAtBottom: root.barAtBottom
            mainBar: root.mainBar
        }
    }
}
