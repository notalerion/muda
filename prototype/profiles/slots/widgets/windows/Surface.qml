// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/windows"

Scope {
    id: root

    required property ShellScreen screen
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool open: false
    property bool panelActive: false
    property bool warmed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-proto-widgets-windows"
    readonly property int reportedExclusiveZone: 0
    readonly property string myScreenName: root.screen ? root.screen.name : ""
    readonly property bool barAtBottom: root.services?.taskbar?.get("place") === "top" ? false : root.tokens?.barAtBottom !== undefined ? Boolean(root.tokens.barAtBottom) : true
    readonly property bool visible: root.committed && root.panelActive
    readonly property bool backingWindowVisible: cardWin.backingWindowVisible

    function syncTheme(): void {
        Looks.sync(root.tokens, root.services, root.bus);
    }

    function closeSlot(): void {
        let closedViaBus = false;
        if (root.bus && root.bus.isOpen("widgets", root.myScreenName)) {
            root.bus.close("widgets", root.myScreenName);
            closedViaBus = true;
        }
        if (root.bus && root.bus.isOpen("widgets", "")) {
            root.bus.close("widgets", "");
            closedViaBus = true;
        }
        if (!closedViaBus) {
            if (contentLoader.item) {
                const view = contentLoader.item as WidgetsContent;
                if (view)
                    view.close();
                else
                    root.panelActive = false;
            } else {
                root.panelActive = false;
            }
        }
    }

    Component.onCompleted: syncTheme()
    onTokensChanged: syncTheme()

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
        onBuild: root.warmed = true
        onRelease: root.warmed = false
    }

    Connections {
        target: root.services?.profile ?? null

        function onModeChanged(): void {
            root.syncTheme();
        }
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
                if (!root.warmed || contentLoader.status !== Loader.Ready) {
                    contentLoader.asynchronous = false;
                    root.warmed = true;
                }
                root.panelActive = true;
                const view = contentLoader.item as WidgetsContent;
                if (view)
                    view.open();
            } else if (contentLoader.item) {
                const view = contentLoader.item as WidgetsContent;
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
                if (root.bus && root.bus.isOpen("widgets", root.myScreenName))
                    root.bus.close("widgets", root.myScreenName);
            }
        }
    }

    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: backdropWin

        screen: root.screen
        visible: root.committed && root.panelActive
        color: "transparent"
        exclusiveZone: 0

        // Not where the panel is: which of the two windows lies on top is up to the compositor
        mask: Region {
            width: backdropWin.width
            height: backdropWin.height

            Region {
                x: contentLoader.x + 12
                y: contentLoader.y + 12
                width: contentLoader.width - 24
                height: contentLoader.height - 24
                intersection: Intersection.Subtract
            }
        }

        WlrLayershell.namespace: "muda-proto-widgets-backdrop-windows"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Normal
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.closeSlot()
        }
    }

    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: cardWin

        screen: root.screen
        visible: root.committed && root.panelActive
        color: "transparent"
        exclusiveZone: 0
        implicitWidth: Math.max(1, Math.ceil(contentLoader.implicitWidth) + 8)
        // Clicks beside the board belong to the backdrop
        mask: Region {
            x: contentLoader.x + 12
            y: contentLoader.y + 12
            width: contentLoader.width - 24
            height: contentLoader.height - 24
        }

        WlrLayershell.namespace: "muda-proto-widgets-windows"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Normal
        WlrLayershell.keyboardFocus: cardWin.visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        anchors {
            top: true
            bottom: true
            left: true
        }

        Item {
            id: hostArea

            anchors.fill: parent
            focus: cardWin.visible
            Keys.onEscapePressed: root.closeSlot()

            Loader {
                id: contentLoader

                anchors {
                    left: parent.left
                    bottom: root.barAtBottom ? parent.bottom : undefined
                    top: root.barAtBottom ? undefined : parent.top
                }
                asynchronous: !root.panelActive
                active: root.committed && (root.warmed || root.panelActive)
                visible: root.panelActive

                sourceComponent: WidgetsContent {
                    services: root.services
                    bus: root.bus
                    screenName: root.myScreenName
                    barAtBottom: root.barAtBottom
                    startOpen: root.panelActive
                    availableWidth: backdropWin.width > 0 ? backdropWin.width : (root.screen ? root.screen.width : 1920)
                    availableHeight: backdropWin.height > 0 ? backdropWin.height : (hostArea.height > 0 ? hostArea.height : 1032)
                    height: implicitHeight

                    onClosed: {
                        root.open = false;
                        root.panelActive = false;
                        if (root.bus && root.bus.isOpen("widgets", root.myScreenName))
                            root.bus.close("widgets", root.myScreenName);
                        if (root.bus && root.bus.isOpen("widgets", ""))
                            root.bus.close("widgets", "");
                    }
                }
            }
        }
    }
}
