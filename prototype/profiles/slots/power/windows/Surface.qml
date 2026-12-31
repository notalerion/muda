// Adapted from end-4/dots-hyprland (modules/waffle/sessionScreen/WaffleSessionScreen.qml), GPL-3.0.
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

    property bool open: false
    property bool warmed: false
    property string openedScreenName: ""
    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""
    readonly property bool isFocusedScreen: {
        const focused = String(root.services?.wm?.focusedMonitor ?? "");
        if (focused === "" && root.services?.displays?.main)
            return root.screenName === root.services.displays.main;
        return focused === "" || root.screenName === "" || root.screenName === focused;
    }

    function closeSlot(): void {
        const opened = root.openedScreenName;
        root.openedScreenName = "";
        root.open = false;
        root.bus.close("power", "");
        if (opened !== "")
            root.bus.close("power", opened);
        const myScreen = root.screen ? root.screen.name : "";
        if (myScreen !== "" && myScreen !== opened)
            root.bus.close("power", myScreen);
    }

    Component.onCompleted: Looks.sync(root.tokens, root.services, root.bus)
    onTokensChanged: Looks.sync(root.tokens, root.services, root.bus)

    visible: root.committed && root.open
    color: "#000000"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "muda-proto-power-windows"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: !root.visible
        ? WlrKeyboardFocus.None
        : (root.isFocusedScreen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)

    Connections {
        target: root.services?.profile ?? null

        function onModeChanged(): void {
            Looks.sync(root.tokens, root.services, root.bus);
        }
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            const myScreen = root.screen ? root.screen.name : "";
            if (slot === "power" && (screenName === "" || screenName === myScreen)) {
                root.openedScreenName = isOpen ? screenName : "";
                root.open = isOpen;
            }
        }
    }

    PanelLife {
        bus: root.bus
        slot: "power"
        screenName: root.screen ? root.screen.name : ""
        committed: root.committed
        built: root.warmed
        showing: root.visible
        content: contentLoader.item
        onBuild: root.warmed = true
        onRelease: root.warmed = false
    }

    Connections {
        target: root.services?.session ?? null

        function onLockedChanged(): void {
            if (root.services?.session?.locked)
                root.closeSlot();
        }
    }

    Loader {
        id: contentLoader

        anchors.fill: parent
        focus: root.visible
        asynchronous: !root.visible
        active: root.committed && (root.warmed || root.visible)
        visible: root.visible

        sourceComponent: SessionScreenContent {
            services: root.services
            onCloseRequested: root.closeSlot()
        }
    }
}
