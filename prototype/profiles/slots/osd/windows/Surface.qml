// Adapted from end-4/dots-hyprland (waffle/onScreenDisplay/WaffleOSD.qml), GPL-3.0-only.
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

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0

    readonly property string myScreenName: root.screen ? root.screen.name : ""
    readonly property bool isFocusedScreen: {
        if (root.services?.displays)
            return root.services.displays.shows(root.myScreenName);
        const fm = String(root.services?.wm?.focusedMonitor ?? "");
        return fm === "" || fm === root.myScreenName;
    }
    readonly property bool barAtBottom: root.services?.taskbar?.get("place") === "top" ? false : root.tokens?.barAtBottom !== undefined ? Boolean(root.tokens.barAtBottom) : true
    readonly property int osdTimeout: Number(root.tokens?.osdTimeout ?? 2000)

    property bool osdActive: false
    property bool pinnedByBus: false
    property bool forceReopen: false
    property string currentIndicator: "volume"
    property bool readyForEvents: false

    function syncTheme(): void {
        Looks.sync(root.tokens, root.services, root.bus);
    }

    function trigger(kind: string, keepPinned: bool): void {
        const nextKind = kind === "brightness" ? "brightness" : "volume";
        const sameKind = root.currentIndicator === nextKind;
        root.currentIndicator = nextKind;
        if (keepPinned)
            root.pinnedByBus = true;
        root.osdActive = true;
        if (osdLoader.item) {
            const current = osdLoader.item as OSDValue;
            if (current && current.closing) {
                root.forceReopen = true;
                root.forceReopen = false;
                return;
            }
            if (sameKind && current) {
                if (root.pinnedByBus)
                    current.timer.stop();
                else
                    current.timer.restart();
            }
        }
    }

    function dismissOsd(): void {
        root.osdActive = false;
        root.pinnedByBus = false;
        if (root.bus && root.bus.isOpen("osd", root.myScreenName))
            root.bus.close("osd", root.myScreenName);
    }

    Component.onCompleted: {
        syncTheme();
        if (root.bus && root.bus.isOpen("osd", root.myScreenName))
            root.trigger(root.currentIndicator, true);
        Qt.callLater(() => {
            root.readyForEvents = true;
        });
    }
    onTokensChanged: syncTheme()

    visible: root.committed && root.osdActive
    color: "transparent"
    exclusiveZone: 0

    WlrLayershell.namespace: "muda-proto-osd-windows"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Normal
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        top: !root.barAtBottom
        bottom: root.barAtBottom
    }

    mask: Region {
        item: osdLoader
    }

    implicitWidth: Math.max(1, osdLoader.implicitWidth)
    implicitHeight: Math.max(1, osdLoader.implicitHeight)

    Connections {
        target: root.services?.profile ?? null

        function onModeChanged(): void {
            root.syncTheme();
        }
    }

    Connections {
        target: root.services?.audio ?? null

        function onVolumeChanged(): void {
            if (root.committed && root.readyForEvents && root.isFocusedScreen
                && !(root.bus && root.bus.isOpen("quickSettings", root.myScreenName)))
                root.trigger("volume", false);
        }

        function onMutedChanged(): void {
            if (root.committed && root.readyForEvents && root.isFocusedScreen
                && !(root.bus && root.bus.isOpen("quickSettings", root.myScreenName)))
                root.trigger("volume", false);
        }
    }

    Connections {
        target: root.services?.brightness ?? null

        function onLevelChanged(screenName: string): void {
            if (root.committed && root.readyForEvents && (screenName === "" || screenName === root.myScreenName)
                && !(root.bus && root.bus.isOpen("quickSettings", root.myScreenName)))
                root.trigger("brightness", false);
        }
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "osd")
                return;
            if (screenName !== "" && screenName !== root.myScreenName)
                return;
            if (isOpen) {
                root.trigger(root.currentIndicator, true);
            } else {
                root.pinnedByBus = false;
                if (osdLoader.item) {
                    const current = osdLoader.item as OSDValue;
                    if (current)
                        current.requestClose();
                    else
                        root.osdActive = false;
                } else {
                    root.osdActive = false;
                }
            }
        }

        function onEvent(topic: string, screenName: string, payload: var): void {
            if (topic !== "osd.trigger")
                return;
            if (screenName !== "" && screenName !== root.myScreenName)
                return;
            if (root.committed)
                root.trigger(String(payload?.kind ?? "volume"), false);
        }
    }

    Loader {
        id: osdLoader

        anchors.fill: parent
        active: root.committed && root.osdActive && !root.forceReopen
        sourceComponent: root.currentIndicator === "brightness" ? brightnessComp : volumeComp
    }

    Component {
        id: volumeComp

        VolumeOSD {
            id: volOsd

            services: root.services
            barAtBottom: root.barAtBottom
            timeoutMs: root.osdTimeout
            autoClose: !root.pinnedByBus
            onClosed: {
                if (osdLoader.item === volOsd)
                    root.dismissOsd();
            }
        }
    }

    Component {
        id: brightnessComp

        BrightnessOSD {
            id: brightOsd

            services: root.services
            screenName: root.myScreenName
            barAtBottom: root.barAtBottom
            timeoutMs: root.osdTimeout
            autoClose: !root.pinnedByBus
            onClosed: {
                if (osdLoader.item === brightOsd)
                    root.dismissOsd();
            }
        }
    }
}
