// Adapted from end-4/dots-hyprland (waffle/actionCenter/WaffleActionCenter.qml), GPL-3.0-only.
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

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-proto-quickSettings-windows"
    readonly property int reportedExclusiveZone: 0

    readonly property string myScreenName: root.screen ? root.screen.name : ""
    readonly property bool barAtBottom: root.services?.taskbar?.get("place") === "top" ? false : root.tokens?.barAtBottom !== undefined ? Boolean(root.tokens.barAtBottom) : true
    readonly property var configuredToggles: Array.isArray(root.tokens?.toggles) ? root.tokens.toggles : null

    property bool open: false
    property bool panelActive: false
    property bool warmed: false

    readonly property bool visible: root.committed && root.panelActive
    readonly property bool backingWindowVisible: Boolean((cardLoader.item as CardWindow)?.backingWindowVisible)

    function syncTheme(): void {
        Looks.sync(root.tokens, root.services, root.bus);
    }

    Component.onCompleted: {
        syncTheme();
        if (root.bus && root.bus.isOpen("quickSettings", root.myScreenName)) {
            root.open = true;
            root.panelActive = true;
            root.warmed = true;
        }
    }
    onTokensChanged: syncTheme()

    onCommittedChanged: {
        if (!root.committed) {
            root.open = false;
            root.panelActive = false;
        }
    }

    PanelLife {
        bus: root.bus
        slot: "quickSettings"
        screenName: root.screen ? root.screen.name : ""
        committed: root.committed
        built: root.warmed
        showing: root.panelActive
        services: root.services
        keep: true
        delay: 450
        content: cardLoader.item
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
            if (slot !== "quickSettings")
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
            } else if (cardLoader.item) {
                const win = cardLoader.item as CardWindow;
                if (win)
                    win.requestClose();
                else
                    root.panelActive = false;
            } else {
                root.panelActive = false;
            }
        }
    }

    Backdrop {
        readonly property CardWindow card: cardLoader.item as CardWindow

        screen: root.screen
        bus: root.bus
        slot: "quickSettings"
        open: root.committed && root.open && root.panelActive
        panel: Qt.rect(area.width - (card?.width ?? 0), root.barAtBottom ? area.height - (card?.height ?? 0) : 0, card?.width ?? 0, card?.height ?? 0)
        onPressed: root.bus.close("quickSettings", root.myScreenName)
    }

    Loader {
        id: cardLoader

        asynchronous: !root.panelActive
        active: root.committed && (root.warmed || root.panelActive)
        sourceComponent: CardWindow {}
    }

    // qmllint disable uncreatable-type
    component CardWindow: PanelWindow {
        // qmllint enable uncreatable-type
        id: cardWin

        function requestOpen(): void {
            actionContent.open();
        }

        function requestClose(): void {
            actionContent.close();
        }

        screen: root.screen
        visible: root.committed && root.panelActive
        color: "transparent"
        exclusiveZone: 0
        implicitWidth: Math.max(1, Math.ceil(actionContent.implicitWidth) + 8)
        implicitHeight: Math.max(1, Math.ceil(actionContent.implicitHeight) + 8)

        WlrLayershell.namespace: "muda-proto-quickSettings-windows"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Normal
        WlrLayershell.keyboardFocus: cardWin.visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        anchors {
            right: true
            bottom: root.barAtBottom
            top: !root.barAtBottom
        }

        Item {
            anchors.fill: parent
            focus: cardWin.visible
            Keys.onEscapePressed: root.bus.close("quickSettings", root.myScreenName)

            ActionCenterContent {
                id: actionContent

                anchors {
                    right: parent.right
                    bottom: root.barAtBottom ? parent.bottom : undefined
                    top: root.barAtBottom ? undefined : parent.top
                }
                visible: root.panelActive
                services: root.services
                bus: root.bus
                screenName: root.myScreenName
                barAtBottom: root.barAtBottom
                customToggles: root.configuredToggles
                startOpen: root.panelActive

                onClosed: {
                    root.open = false;
                    root.panelActive = false;
                    if (root.bus && root.bus.isOpen("quickSettings", root.myScreenName))
                        root.bus.close("quickSettings", root.myScreenName);
                }
            }
        }
    }
}
