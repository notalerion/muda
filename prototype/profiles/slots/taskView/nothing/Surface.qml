// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph Task View surface: workspace overview and window grid.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool open: false
    property bool panelActive: false
    property bool warmed: false
    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""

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

    visible: root.committed && root.panelActive
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "muda-proto-taskView-nothing"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Normal
    WlrLayershell.keyboardFocus: root.committed && root.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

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
                if (!root.warmed || panelLoader.status !== Loader.Ready) {
                    panelLoader.asynchronous = false;
                    root.warmed = true;
                }
                root.panelActive = true;
                const view = panelLoader.item as TaskViewContent;
                if (view)
                    view.open();
            } else if (panelLoader.item) {
                const view = panelLoader.item as TaskViewContent;
                if (view)
                    view.close();
                else
                    root.panelActive = false;
            } else {
                root.panelActive = false;
            }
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
        id: panelLoader

        anchors.fill: parent
        asynchronous: !root.panelActive
        active: root.committed && (root.warmed || root.panelActive)
        visible: root.panelActive

        sourceComponent: TaskViewContent {
            services: root.services
            theme: glyphTheme
            screenName: root.screenName
            panelVisible: root.panelActive
            screenWidth: root.screen ? root.screen.width : root.width
            screenHeight: root.screen ? root.screen.height : root.height

            onCloseRequested: root.closeSlot()
            onClosed: {
                if (!root.open)
                    root.panelActive = false;
            }
        }
    }
}
