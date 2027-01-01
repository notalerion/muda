// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at SwitcherSurface.qml, ScreenPanel.qml and the Surface.qml of each slot, which had this once each
// A panel without a look: it opens and closes with the bus, holds the keyboard, closes at Escape and at a click beside it, gives the
// keyboard to a window that opens, and lets its picture go. The style gives `view` (a PanelView), its place and its way.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

Scope {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    required property string slot
    required property string style
    required property Component view

    // All four: the whole screen. Else the window is as large as the picture and stands at these edges
    property var edges: ["top", "bottom", "left", "right"]
    property bool overBar: false
    // Nothing of the windows below is seen: one that opens there does not get the keyboard
    property bool covers: false
    property bool staysBesideNewWindow: false
    // Leaves the keyboard and the rest of the screen alone
    property bool passive: false
    property bool keyboard: true
    // Built ahead on the screen where it was used last
    property bool keep: false
    // Built anew each time
    property bool fresh: false
    // The part of the window that takes the pointer
    property rect hitArea: Qt.rect(0, 0, root.width, root.height)

    property bool open: false
    property bool alive: false
    property bool warmed: false
    property bool given: false
    property bool holdsKeyboard: false
    property bool newWindowWaits: false
    property string newWindow: ""
    property var arriving: null
    property var startedBefore: []

    readonly property bool surfaceReady: true
    readonly property string surfaceNamespace: `muda-proto-${root.slot}-${root.style}`
    readonly property string screenName: root.screen?.name ?? ""
    readonly property bool wanted: root.committed && root.open
    readonly property bool whole: root.edges.length === 4
    readonly property PanelWindow window: loader.item as PanelWindow
    readonly property PanelView picture: (loader.item as Host)?.picture ?? null
    readonly property bool visible: root.window?.visible ?? false
    readonly property bool backingWindowVisible: root.window?.backingWindowVisible ?? false
    readonly property real width: root.window?.width || (root.screen?.width ?? 0)
    readonly property real height: root.window?.height || (root.screen?.height ?? 0)

    function tr(text: string): string {
        return root.services.i18n?.tr(text) ?? text;
    }

    function dismiss(): void {
        for (const name of [root.screenName, ""]) {
            if (root.bus.isOpen(root.slot, name))
                root.bus.close(root.slot, name);
        }
    }

    function show(): void {
        root.given = false;
        root.alive = true;
        if (!root.picture) {
            root.dismiss();
            return;
        }
        root.newWindowWaits = false;
        root.arriving = null;
        root.startedBefore = root.services.apps?.awaited() ?? [];
        root.holdsKeyboard = true;
        root.picture.firstFocus?.forceActiveFocus();
        root.picture.opening();
        root.picture.motion.open();
    }

    function leave(): void {
        if (!root.backingWindowVisible)
            root.holdsKeyboard = false;
        if (root.picture?.motion.shown)
            root.picture.motion.close();
        else
            root.alive = false;
    }

    function windowArrived(nextEvent: string): void {
        const { address, windowClass } = root.arriving;
        root.arriving = null;
        root.windowOpened(address, windowClass, nextEvent === `muda-shell>>opens>>${address},waits`);
    }

    function windowOpened(address: string, windowClass: string, waits: bool): void {
        const late = root.wanted ? root.services.apps?.whose(windowClass, root.startedBefore) : null;
        if (late)
            root.startedBefore = root.startedBefore.filter(s => s !== late);
        if (waits)
            return;
        root.newWindow = address;
        root.newWindowWaits = root.holdsKeyboard;
        if (late)
            return;
        root.given = true;
        if (!root.staysBesideNewWindow)
            root.dismiss();
    }

    function windowClosed(): void {
        root.newWindow = "";
        root.newWindowWaits = false;
        root.given = false;
        root.holdsKeyboard = root.holdsKeyboard || root.wanted;
    }

    function keyboardReleased(): void {
        root.holdsKeyboard = false;
        if (!root.newWindowWaits)
            return;
        root.newWindowWaits = false;
        root.services.wm?.focusWindow(root.newWindow);
    }

    function start(near: string, far: string, size: real, room: real): real {
        return root.edges.includes(near) ? 0 : root.edges.includes(far) ? room - size : (room - size) / 2;
    }

    Component.onCompleted: root.open = [root.screenName, ""].some(name => root.bus.isOpen(root.slot, name))
    onWantedChanged: root.wanted ? root.show() : root.leave()
    onCommittedChanged: {
        if (root.committed)
            return;
        root.picture?.motion.reset();
        root.open = root.alive = false;
    }

    PanelKeeper {
        bus: root.bus
        slot: root.slot
        screenName: root.screenName
        committed: root.committed && !root.fresh
        built: root.warmed
        showing: root.alive
        services: root.services
        keep: root.keep
        content: root.picture
        onBuild: root.warmed = !root.fresh
        onRelease: root.warmed = false
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot === root.slot && (screenName === "" || screenName === root.screenName))
                root.open = isOpen;
        }

        function onEvent(topic: string, screenName: string, payload: var): void {
            if (topic !== `${root.slot}.follow` || screenName !== root.screenName || !root.picture)
                return;
            if (payload.settle)
                root.picture.motion.settle();
            else
                root.picture.motion.follow(payload.at);
        }
    }

    Connections {
        target: root.picture?.motion ?? null

        function onClosed(): void {
            if (!root.wanted)
                root.alive = false;
        }
    }

    Connections {
        target: root.picture

        function onCloseRequested(): void {
            root.dismiss();
        }
    }

    Connections {
        target: (root.wanted || root.holdsKeyboard) && root.keyboard && !root.passive && !root.covers ? Hyprland : null

        // Hyprland refuses the focus until the layer has let go, and says that by an active window without an address:
        // https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/desktop/view/LayerSurface.cpp#L425
        function onRawEvent(event: HyprlandEvent): void {
            if (root.arriving)
                root.windowArrived(event.data.trim());
            const lettingGo = root.holdsKeyboard && (root.given || !root.wanted);
            if (event.name === "closewindow" && event.data === root.newWindow) {
                root.windowClosed();
            } else if (event.name === "openwindow") {
                const [address, desktop, windowClass] = event.parse(4);
                if (desktop === Hyprland.focusedWorkspace?.name)
                    root.arriving = { address, windowClass };
            } else if (lettingGo && (event.name === "activewindowv2" && event.data === "" || event.name === "closelayer" && event.data === root.surfaceNamespace)) {
                root.keyboardReleased();
            }
        }
    }

    Backdrop {
        screen: root.screen
        bus: root.bus
        slot: root.slot
        wholeScreen: root.whole
        overBar: root.overBar && !root.whole
        open: root.wanted && !root.passive
        panel: Qt.rect(root.start("left", "right", root.width, area.width) + root.hitArea.x, root.start("top", "bottom", root.height, area.height) + root.hitArea.y, root.hitArea.width, root.hitArea.height)
        onPressed: root.dismiss()
    }

    Loader {
        id: loader

        asynchronous: !root.alive
        active: root.committed && (root.warmed || root.alive)
        sourceComponent: Host {}
    }

    // qmllint disable uncreatable-type
    component Host: PanelWindow {
        // qmllint enable uncreatable-type
        id: host

        readonly property PanelView picture: holder.item as PanelView

        screen: root.screen
        visible: root.committed && root.alive && host.picture !== null
        color: "transparent"
        implicitWidth: Math.max(1, Math.ceil(host.picture?.implicitWidth ?? 0))
        implicitHeight: Math.max(1, Math.ceil(host.picture?.implicitHeight ?? 0))

        WlrLayershell.namespace: root.surfaceNamespace
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: root.overBar ? ExclusionMode.Ignore : ExclusionMode.Normal
        WlrLayershell.keyboardFocus: root.wanted && root.keyboard && !root.passive && !root.given ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        anchors {
            top: root.edges.includes("top")
            bottom: root.edges.includes("bottom")
            left: root.edges.includes("left")
            right: root.edges.includes("right")
        }

        mask: Region {
            x: root.hitArea.x
            y: root.hitArea.y
            width: root.open ? root.hitArea.width : 0
            height: root.open ? root.hitArea.height : 0
        }

        MouseArea {
            anchors.fill: parent
            enabled: root.whole && !root.passive
            acceptedButtons: Qt.AllButtons
            onClicked: root.dismiss()
        }

        FocusScope {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: root.dismiss()

            Loader {
                id: holder

                anchors.fill: parent
                focus: true
                visible: root.alive
                sourceComponent: root.view
            }
        }
    }
}
