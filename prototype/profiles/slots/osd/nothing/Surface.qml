// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/glyph/Glyph.qml
// Volume, microphone and brightness at the right edge, from below
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing/glyph"

Scope {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool osdActive: false
    property bool pinnedByBus: false
    property bool readyForEvents: false
    property string indicatorKind: "volume"
    property real brightnessSnapshot: 1.0

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-proto-osd-nothing"
    readonly property int reportedExclusiveZone: 0
    readonly property bool visible: Boolean((winLoader.item as PanelWindow)?.visible)
    readonly property bool backingWindowVisible: Boolean((winLoader.item as PanelWindow)?.backingWindowVisible)

    readonly property string screenNameKey: root.screen ? root.screen.name : ""
    readonly property bool isFocusedScreen: {
        if (root.services?.displays)
            return root.services.displays.shows(root.screenNameKey);
        const fm = String(root.services?.wm?.focusedMonitor ?? "");
        return fm === "" || fm === root.screenNameKey;
    }

    readonly property int osdTimeoutMs: Math.max(800, Number(root.tokens?.osdTimeout ?? 3000))

    readonly property bool isMutedState: root.indicatorKind === "volume"
        ? Boolean(root.services?.audio?.muted)
        : (root.indicatorKind === "mic" ? Boolean(root.services?.audio?.micMuted) : false)

    readonly property real rawLevel: {
        if (root.indicatorKind === "brightness")
            return Math.max(0, Math.min(1, root.brightnessSnapshot));
        if (root.indicatorKind === "mic") {
            if (Boolean(root.services?.audio?.micMuted))
                return 0;
            return Math.max(0, Number(root.services?.audio?.micVolume ?? 0.5));
        }
        if (Boolean(root.services?.audio?.muted))
            return 0;
        return Math.max(0, Number(root.services?.audio?.volume ?? 0.5));
    }

    readonly property real barFraction: Math.max(0, Math.min(1, root.rawLevel))
    readonly property int displayPercent: Math.round(root.rawLevel * 100)

    readonly property string sign: root.indicatorKind === "brightness" ? "\u{F00E0}"
        : root.indicatorKind === "mic" ? (root.isMutedState ? "\u{F036D}" : "\u{F036C}")
        : root.isMutedState ? "\u{F075F}" : "\u{F057E}"

    function refreshBrightness(): void {
        if (root.services?.brightness && typeof root.services.brightness.levelFor === "function")
            root.brightnessSnapshot = Math.max(0, Math.min(1, Number(root.services.brightness.levelFor(root.screenNameKey) ?? 1.0)));
    }

    function showIndicator(kind: string, keepPinned: bool): void {
        // Quick settings show the same value in their own sliders
        if (!keepPinned && root.bus?.isOpen("quickSettings", root.screenNameKey))
            return;
        const normalized = (kind === "brightness" || kind === "mic") ? kind : "volume";
        if (normalized === "brightness")
            root.refreshBrightness();
        root.indicatorKind = normalized;
        root.osdActive = true;
        if (keepPinned) {
            root.pinnedByBus = true;
            hideTimer.stop();
        } else if (!root.pinnedByBus) {
            hideTimer.restart();
        }
    }

    function dismissOsd(): void {
        hideTimer.stop();
        root.osdActive = false;
        root.pinnedByBus = false;
    }

    Component.onCompleted: {
        root.refreshBrightness();
        if (root.bus && typeof root.bus.isOpen === "function" && root.bus.isOpen("osd", root.screenNameKey))
            root.showIndicator("volume", true);
    }

    onCommittedChanged: {
        if (!root.committed) {
            root.readyForEvents = false;
            root.dismissOsd();
        }
    }

    // Single 1 s arming delay after commit so PipeWire initial volume sync does not flash OSD at start-up
    Timer {
        id: armTimer

        interval: 1000
        repeat: false
        running: root.committed && !root.readyForEvents
        onTriggered: root.readyForEvents = true
    }

    Timer {
        id: hideTimer

        interval: root.osdTimeoutMs
        repeat: false
        onTriggered: {
            if (!root.pinnedByBus)
                root.osdActive = false;
        }
    }

    Skin {
        tokens: root.tokens
        services: root.services
    }

    Connections {
        target: root.services?.audio ?? null

        function onVolumeChanged(): void {
            if (root.committed && root.readyForEvents && root.isFocusedScreen)
                root.showIndicator("volume", false);
        }

        function onMutedChanged(): void {
            if (root.committed && root.readyForEvents && root.isFocusedScreen)
                root.showIndicator("volume", false);
        }

        function onMicVolumeChanged(): void {
            if (root.committed && root.readyForEvents && root.isFocusedScreen)
                root.showIndicator("mic", false);
        }

        function onMicMutedChanged(): void {
            if (root.committed && root.readyForEvents && root.isFocusedScreen)
                root.showIndicator("mic", false);
        }
    }

    Connections {
        target: root.services?.brightness ?? null

        function onLevelChanged(screenName: string): void {
            if (root.committed && root.readyForEvents && (screenName === "" || screenName === root.screenNameKey))
                root.showIndicator("brightness", false);
        }
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "osd")
                return;
            if (screenName !== "" && screenName !== root.screenNameKey)
                return;
            if (isOpen)
                root.showIndicator(root.indicatorKind, true);
            else
                root.dismissOsd();
        }

        function onEvent(topic: string, screenName: string, payload: var): void {
            if (topic !== "osd.trigger")
                return;
            if (screenName !== "" && screenName !== root.screenNameKey)
                return;
            if (root.committed)
                root.showIndicator(String(payload?.kind ?? "volume"), false);
        }
    }

    Loader {
        id: winLoader

        active: root.committed && root.osdActive

        // qmllint disable uncreatable-type
        sourceComponent: PanelWindow {
            // qmllint enable uncreatable-type
            id: win

            screen: root.screen
            visible: root.committed && root.osdActive
            color: "transparent"
            implicitWidth: Math.ceil(160 * stage.s)
            implicitHeight: Math.ceil(520 * stage.s)

            anchors {
                right: true
            }

            WlrLayershell.namespace: root.surfaceNamespace
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            // Click-through overlay: pointer input passes entirely through OSD
            mask: Region {}

            Stage {
                id: stage

                screen: root.screen

                Lit {
                    x: 150
                    y: 10
                    width: 5
                    height: 500
                    n: 20
                    vertical: true
                    f: root.barFraction
                }
                Tag {
                    vertical: true
                    anchors { right: parent.right; rightMargin: 26; verticalCenter: parent.verticalCenter }

                    Icon {
                        text: root.sign
                    }
                    Num {
                        text: root.displayPercent
                        font.pixelSize: 30
                    }
                }
            }
        }
    }
}
