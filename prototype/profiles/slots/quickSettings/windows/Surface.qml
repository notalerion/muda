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
    property bool backdropDue: false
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

        readonly property int cardW: (cardLoader.item as CardWindow)?.width ?? 0
        readonly property int cardH: (cardLoader.item as CardWindow)?.height ?? 0

        screen: root.screen
        visible: root.committed && root.panelActive
        color: "transparent"
        exclusiveZone: 0

        // Not where the panel is: which of the two windows lies on top is up to the compositor
        mask: Region {
            width: backdropWin.width
            height: backdropWin.height

            Region {
                x: backdropWin.width - backdropWin.cardW
                y: root.barAtBottom ? backdropWin.height - backdropWin.cardH : 0
                width: backdropWin.cardW
                height: backdropWin.cardH
                intersection: Intersection.Subtract
            }
        }

        WlrLayershell.namespace: "muda-proto-quickSettings-backdrop-windows"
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
            onClicked: root.bus.close("quickSettings", root.myScreenName)
        }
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
