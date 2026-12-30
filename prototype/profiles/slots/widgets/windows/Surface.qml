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
    property bool backdropDue: false
    property bool warmed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-proto-widgets-windows"
    readonly property int reportedExclusiveZone: 0
    readonly property string myScreenName: root.screen ? root.screen.name : ""
    readonly property bool barAtBottom: root.services?.taskbar?.get("place") === "top" ? false : root.tokens?.barAtBottom !== undefined ? Boolean(root.tokens.barAtBottom) : true
    readonly property bool visible: root.committed && root.panelActive
    readonly property bool backingWindowVisible: Boolean((cardLoader.item as CardWindow)?.backingWindowVisible)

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
            const win = cardLoader.item as CardWindow;
            if (win)
                win.requestClose();
            else
                root.panelActive = false;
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
                if (!root.warmed || cardLoader.status !== Loader.Ready) {
                    cardLoader.asynchronous = false;
                    root.warmed = true;
                }
                root.panelActive = true;
                const win = cardLoader.item as CardWindow;
                if (win)
                    win.requestOpen();
            } else {
                const win = cardLoader.item as CardWindow;
                if (win)
                    win.requestClose();
                else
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

    // What catches the clicks beside the panel is a window as large as the screen: made after the way in, not during it
    onPanelActiveChanged: root.backdropDue = false

    Timer {
        interval: 300
        running: root.panelActive
        onTriggered: root.backdropDue = root.panelActive
    }

    Loader {
        active: root.committed && root.panelActive && root.backdropDue
        sourceComponent: BackdropWindow {}
    }

    Loader {
        id: cardLoader

        asynchronous: !root.panelActive
        active: root.committed && (root.warmed || root.panelActive)
        sourceComponent: CardWindow {}
    }

    // qmllint disable uncreatable-type
    component BackdropWindow: PanelWindow {
        // qmllint enable uncreatable-type
        id: backdropWin

        readonly property rect cardMaskRect: (cardLoader.item as CardWindow)?.contentRect ?? Qt.rect(0, 0, 0, 0)

        screen: root.screen
        visible: root.committed && root.panelActive
        color: "transparent"
        exclusiveZone: 0

        // Not where the panel is: which of the two windows lies on top is up to the compositor
        mask: Region {
            width: backdropWin.width
            height: backdropWin.height

            Region {
                x: backdropWin.cardMaskRect.x
                y: backdropWin.cardMaskRect.y
                width: backdropWin.cardMaskRect.width
                height: backdropWin.cardMaskRect.height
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
    component CardWindow: PanelWindow {
        // qmllint enable uncreatable-type
        id: cardWin

        readonly property rect contentRect: Qt.rect(widgetsView.x + 12, widgetsView.y + 12, Math.max(0, widgetsView.width - 24), Math.max(0, widgetsView.height - 24))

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
        implicitWidth: Math.max(1, Math.ceil(widgetsView.implicitWidth) + 8)
        // Clicks beside the board belong to the backdrop
        mask: Region {
            x: cardWin.contentRect.x
            y: cardWin.contentRect.y
            width: cardWin.contentRect.width
            height: cardWin.contentRect.height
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

            WidgetsContent {
                id: widgetsView

                anchors {
                    left: parent.left
                    bottom: root.barAtBottom ? parent.bottom : undefined
                    top: root.barAtBottom ? undefined : parent.top
                }
                visible: root.panelActive
                services: root.services
                bus: root.bus
                screenName: root.myScreenName
                barAtBottom: root.barAtBottom
                startOpen: root.panelActive
                availableWidth: root.screen ? root.screen.width : 1920
                availableHeight: hostArea.height > 0 ? hostArea.height : (root.screen ? root.screen.height - 48 : 1032)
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
