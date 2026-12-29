// SPDX-License-Identifier: GPL-3.0-or-later
// Recording: the Game Bar (Windows+G), and what the Snipping Tool shows while it records.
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
    readonly property string surfaceNamespace: "muda-proto-recorder-windows"
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""
    readonly property var capture: root.services.capture
    readonly property bool visible: bar.visible || overlay.visible
    readonly property bool backingWindowVisible: bar.backingWindowVisible

    property bool open: false

    function dismiss(): void {
        root.bus.close("recorder", root.screenName);
    }

    Component.onCompleted: Looks.sync(root.tokens, root.services, root.bus)
    onTokensChanged: Looks.sync(root.tokens, root.services, root.bus)
    onCommittedChanged: {
        if (!root.committed)
            root.open = false;
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "recorder" || (screenName !== "" && screenName !== root.screenName))
                return;
            if (isOpen && root.services.session?.locked) {
                root.dismiss();
                return;
            }
            root.open = isOpen;
            if (!isOpen)
                (content.item as GameBar)?.close();
        }
    }

    Connections {
        target: root.services.session ?? null

        function onLockedChanged(): void {
            if (root.services.session.locked && root.open)
                root.dismiss();
        }
    }

    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: bar

        screen: root.screen
        visible: root.committed && (root.open || content.item !== null)
        color: "transparent"

        WlrLayershell.namespace: "muda-proto-recorder-windows"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        Loader {
            id: content

            property bool shown: false

            anchors.fill: parent
            focus: true
            active: root.committed && (root.open || content.shown)
            onLoaded: content.shown = true

            sourceComponent: GameBar {
                services: root.services
                screen: root.screen
                focus: true
                onDismissed: root.dismiss()
                onClosed: content.shown = false
            }
        }
    }

    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: overlay

        // The strip of a whole screen goes to another one: it must not be in the video
        readonly property bool mine: root.screenName === root.capture.recordScreen
        readonly property bool counts: root.capture.counting > 0 && overlay.mine
        readonly property bool records: root.capture.recording && (root.capture.area ? overlay.mine : !overlay.mine && root.capture.recordScreen !== "" && root.screenName === root.services.wm?.focusedMonitor)

        screen: root.screen
        visible: root.committed && (overlay.counts || overlay.records)
        color: "transparent"

        WlrLayershell.namespace: "muda-proto-recorder-strip-windows"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        mask: Region {
            item: (strip.item as RecordOverlay)?.strip ?? null
        }

        Loader {
            id: strip

            anchors.fill: parent
            active: overlay.visible

            sourceComponent: RecordOverlay {
                services: root.services
                screen: root.screen
            }
        }
    }
}
