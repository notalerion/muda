// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph Widgets board surface (bento deck: weather, calendar, system dials, media & activity).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"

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
    readonly property string surfaceNamespace: "muda-proto-widgets-nothing"
    readonly property int reportedExclusiveZone: 0
    readonly property string myScreenName: root.screen ? root.screen.name : ""
    readonly property bool barAtBottom: root.tokens?.barAtBottom !== undefined ? Boolean(root.tokens.barAtBottom) : false
    readonly property bool visible: Boolean((winLoader.item as PanelWindow)?.visible)
    readonly property bool backingWindowVisible: Boolean((winLoader.item as PanelWindow)?.backingWindowVisible)

    function closeSlot(): void {
        if (root.bus && root.bus.isOpen("widgets", root.myScreenName))
            root.bus.close("widgets", root.myScreenName);
        else if (root.bus && root.bus.isOpen("widgets", ""))
            root.bus.close("widgets", "");
        else if (winLoader.item)
            (winLoader.item as WidgetsWindow)?.requestClose();
        else
            root.panelActive = false;
    }

    onCommittedChanged: {
        if (!root.committed) {
            root.open = false;
            root.panelActive = false;
        }
    }

    PanelLife {
        bus: root.bus
        slot: "widgets"
        screenName: root.screen ? root.screen.name : ""
        committed: root.committed
        built: root.warmed
        showing: root.panelActive
        content: winLoader.item
        onBuild: root.warmed = true
        onRelease: root.warmed = false
    }

    GlyphTheme {
        id: glyphTheme

        tokens: root.tokens
        services: root.services
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "widgets")
                return;
            if (screenName !== "" && screenName !== root.myScreenName)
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
                    (winLoader.item as WidgetsWindow)?.requestOpen();
            } else if (winLoader.item) {
                (winLoader.item as WidgetsWindow)?.requestClose();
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
                if (root.bus && root.bus.isOpen("widgets", root.myScreenName))
                    root.bus.close("widgets", root.myScreenName);
            }
        }
    }

    Loader {
        id: winLoader

        asynchronous: !root.panelActive
        active: root.committed && (root.warmed || root.panelActive)
        sourceComponent: WidgetsWindow {}
    }

    // qmllint disable uncreatable-type
    component WidgetsWindow: PanelWindow {
        // qmllint enable uncreatable-type
        id: win

        function requestOpen(): void {
            widgetsView.open();
        }

        function requestClose(): void {
            widgetsView.close();
        }

        screen: root.screen
        visible: root.committed && root.panelActive
        color: "transparent"
        exclusiveZone: 0

        WlrLayershell.namespace: root.surfaceNamespace
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Normal
        WlrLayershell.keyboardFocus: root.committed && root.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        Item {
            id: hostArea

            anchors.fill: parent
            focus: win.visible
            Keys.onEscapePressed: root.closeSlot()

            MouseArea {
                anchors.fill: parent
                onClicked: root.closeSlot()
            }

            WidgetsContent {
                id: widgetsView

                anchors {
                    left: parent.left
                    top: root.barAtBottom ? undefined : parent.top
                    bottom: root.barAtBottom ? parent.bottom : undefined
                    margins: 12
                }
                visible: root.panelActive
                services: root.services
                theme: glyphTheme
                bus: root.bus
                screenName: root.myScreenName
                startOpen: root.panelActive
                availableWidth: (hostArea.width > 0 ? hostArea.width : (root.screen?.width ?? 1920)) - 24
                availableHeight: (hostArea.height > 0 ? hostArea.height : (root.screen?.height ?? 1080)) - 24

                onCloseRequested: root.closeSlot()
                onClosed: {
                    root.open = false;
                    root.panelActive = false;
                    if (root.bus && root.bus.isOpen("widgets", root.myScreenName))
                        root.bus.close("widgets", root.myScreenName);
                }
            }
        }
    }
}
