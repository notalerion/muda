// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph Task View surface: workspace overview and window grid.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

Scope {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool open: false
    property bool panelActive: false
    property bool warmed: false
    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-proto-taskView-nothing"
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""
    readonly property bool visible: Boolean((winLoader.item as PanelWindow)?.visible)
    readonly property bool backingWindowVisible: Boolean((winLoader.item as PanelWindow)?.backingWindowVisible)

    function closeSlot(): void {
        if (root.bus && root.bus.isOpen("taskView", root.screenName))
            root.bus.close("taskView", root.screenName);
        else if (root.bus && root.bus.isOpen("taskView", ""))
            root.bus.close("taskView", "");
        else {
            root.open = false;
            root.panelActive = false;
        }
    }

    onCommittedChanged: {
        if (!root.committed) {
            root.open = false;
            root.panelActive = false;
        }
    }

    PanelLife {
        bus: root.bus
        slot: "taskView"
        screenName: root.screen ? root.screen.name : ""
        committed: root.committed
        built: root.warmed
        showing: root.panelActive
        onBuild: root.warmed = true
        onRelease: root.warmed = false
    }

    Skin {
        tokens: root.tokens
        services: root.services
    }

    GlyphTheme {
        id: glyphTheme

        tokens: root.tokens
        services: root.services
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "taskView")
                return;
            if (screenName !== "" && screenName !== root.screenName)
                return;

            root.open = isOpen;
            if (isOpen) {
                const wasReady = winLoader.status === Loader.Ready;
                root.panelActive = true; // before the window is built: it opens itself then
                if (!root.warmed || !wasReady) {
                    winLoader.asynchronous = false;
                    root.warmed = true;
                }
                if (wasReady)
                    (winLoader.item as TaskViewWindowHost)?.requestOpen();
            } else if (winLoader.item) {
                (winLoader.item as TaskViewWindowHost)?.requestClose();
            } else {
                root.panelActive = false;
            }
        }

        function onEvent(topic: string, screenName: string, payload: var): void {
            if (topic === "taskView.follow" && screenName === root.screenName)
                (winLoader.item as TaskViewWindowHost)?.underFingers(payload);
        }
    }

    Connections {
        target: root.services?.session ?? null

        function onLockedChanged(): void {
            if (root.services?.session?.locked) {
                root.open = false;
                root.panelActive = false;
                root.closeSlot();
            }
        }
    }

    Loader {
        id: winLoader

        asynchronous: !root.panelActive
        active: root.committed && (root.warmed || root.panelActive)
        sourceComponent: TaskViewWindowHost {}
    }

    // qmllint disable uncreatable-type
    component TaskViewWindowHost: PanelWindow {
        // qmllint enable uncreatable-type
        id: win

        function requestOpen(): void {
            taskViewBody.open();
        }

        function underFingers(to: var): void {
            taskViewBody.underFingers(to);
        }

        function requestClose(): void {
            taskViewBody.close();
        }

        screen: root.screen
        visible: root.committed && root.panelActive
        color: "transparent"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        WlrLayershell.namespace: root.surfaceNamespace
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Normal
        WlrLayershell.keyboardFocus: root.committed && root.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        TaskViewContent {
            id: taskViewBody

            anchors.fill: parent
            visible: root.panelActive
            services: root.services
            theme: glyphTheme
            screenName: root.screenName
            panelVisible: root.panelActive
            screenWidth: root.screen ? root.screen.width : win.width
            screenHeight: root.screen ? root.screen.height : win.height

            onCloseRequested: root.closeSlot()
            onClosed: {
                if (!root.open)
                    root.panelActive = false;
            }
        }
    }
}
