// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph right-edge volume, microphone, and brightness OSD:
// visual design adapted from glyph-rice glyph/Glyph.qml and glyph/Lit.qml (GPL-3.0),
// rewritten for muda tokens, services.audio, services.brightness, responsive geometry, and zero idle wakeups.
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

    readonly property int osdTimeoutMs: Math.max(800, Number(root.tokens?.osdTimeout ?? 2200))
    readonly property int screenHeightHint: root.screen ? Math.max(360, root.screen.height) : 1080
    readonly property int stripWindowHeight: Math.min(440, Math.max(220, Math.round(root.screenHeightHint * 0.42)))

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

    readonly property string kindShortLabel: {
        if (root.indicatorKind === "brightness")
            return root.tr("bri");
        if (root.indicatorKind === "mic")
            return root.isMutedState ? root.tr("mute") : root.tr("mic");
        return root.isMutedState ? root.tr("mute") : root.tr("vol");
    }

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    function refreshBrightness(): void {
        if (root.services?.brightness && typeof root.services.brightness.levelFor === "function")
            root.brightnessSnapshot = Math.max(0, Math.min(1, Number(root.services.brightness.levelFor(root.screenNameKey) ?? 1.0)));
    }

    function showIndicator(kind: string, keepPinned: bool): void {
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

    GlyphPalette {
        id: pal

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
            implicitWidth: 124
            implicitHeight: root.stripWindowHeight

            anchors {
                right: true
            }

            WlrLayershell.namespace: root.surfaceNamespace
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            // Click-through overlay: pointer input passes entirely through OSD
            mask: Region {}

            // Right-edge vertical 20-segment LED strip (fills bottom-up)
            GlyphSegments {
                id: edgeStrip

                x: win.width - 10
                y: 12
                width: 5
                height: Math.max(80, win.height - 24)
                count: 20
                gap: 4
                vertical: true
                value: root.barFraction
                onColor: root.isMutedState ? pal.danger : pal.fg
                offColor: pal.s3
            }

            // Floating vertical value capsule beside the LED strip
            Rectangle {
                id: valueTag

                anchors {
                    right: edgeStrip.left
                    rightMargin: 16
                    verticalCenter: edgeStrip.verticalCenter
                }
                width: Math.max(58, tagContent.implicitWidth + 24)
                height: tagContent.implicitHeight + 28
                radius: Math.round(width / 2)
                color: pal.s1
                border {
                    width: 1
                    color: root.isMutedState ? pal.danger : pal.s3
                }

                Column {
                    id: tagContent

                    anchors.centerIn: parent
                    spacing: 8

                    // Geometric status glyph (speaker, mic, or 8-dot sun ring)
                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 18
                        height: 18

                        // Volume speaker glyph
                        Item {
                            visible: root.indicatorKind === "volume"
                            anchors.centerIn: parent
                            width: 16
                            height: 14

                            Rectangle {
                                x: 1
                                y: 5
                                width: 3
                                height: 4
                                radius: 1
                                color: root.isMutedState ? pal.grey : pal.fg
                            }

                            Rectangle {
                                x: 4
                                y: 3
                                width: 3
                                height: 8
                                radius: 1.5
                                color: root.isMutedState ? pal.grey : pal.fg
                            }

                            Rectangle {
                                visible: root.isMutedState
                                x: 10
                                y: 5
                                width: 4
                                height: 4
                                radius: 2
                                color: pal.danger
                            }

                            Rectangle {
                                visible: !root.isMutedState
                                x: 9
                                y: 6
                                width: 2
                                height: 2
                                radius: 1
                                color: root.barFraction > 0.05 ? pal.fg : pal.s3
                            }

                            Rectangle {
                                visible: !root.isMutedState
                                x: 13
                                y: 4
                                width: 2
                                height: 6
                                radius: 1
                                color: root.barFraction > 0.55 ? pal.fg : pal.s3
                            }
                        }

                        // Microphone capsule glyph
                        Item {
                            visible: root.indicatorKind === "mic"
                            anchors.centerIn: parent
                            width: 14
                            height: 16

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 1
                                width: 6
                                height: 9
                                radius: 3
                                color: root.isMutedState ? pal.grey : pal.fg
                            }

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 11
                                width: 10
                                height: 2
                                radius: 1
                                color: root.isMutedState ? pal.grey : pal.fg
                            }

                            Rectangle {
                                visible: root.isMutedState
                                x: 10
                                y: 1
                                width: 4
                                height: 4
                                radius: 2
                                color: pal.danger
                            }
                        }

                        // Brightness 8-dot sun ring
                        Item {
                            visible: root.indicatorKind === "brightness"
                            anchors.fill: parent

                            GlyphRing {
                                anchors.fill: parent
                                count: 8
                                dotSize: 2.5
                                value: 1.0
                                onColor: pal.fg
                                offColor: pal.s3
                                animated: false
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                width: 5
                                height: 5
                                radius: 2.5
                                color: pal.fg
                            }
                        }
                    }

                    GlyphNum {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: String(root.displayPercent)
                        px: 26
                        color: root.isMutedState ? pal.danger : pal.fg
                    }

                    GlyphLabel {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.kindShortLabel
                        px: 9
                        color: pal.grey
                    }
                }
            }
        }
    }
}
