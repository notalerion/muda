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
    // The strip of a whole screen goes to another one: it must not be in the video
    readonly property bool mine: root.screenName === root.capture.recordScreen
    readonly property bool counts: root.capture.counting > 0 && root.mine
    readonly property bool records: root.capture.recording && (root.capture.area ? root.mine : !root.mine && root.capture.recordScreen !== "" && root.screenName === root.services.wm?.focusedMonitor)
    readonly property bool overlayActive: root.committed && (root.counts || root.records)
    property bool open: false
    property bool barShown: false
    readonly property bool visible: Boolean((barLoader.item as PanelWindow)?.visible || (overlayLoader.item as PanelWindow)?.visible)
    readonly property bool backingWindowVisible: Boolean((barLoader.item as PanelWindow)?.backingWindowVisible)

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
            if (isOpen)
                root.barShown = true;
            else
                (barLoader.item as BarWindow)?.requestClose();
        }
    }

    Connections {
        target: root.services.session ?? null

        function onLockedChanged(): void {
            if (root.services.session.locked && root.open)
                root.dismiss();
        }
    }

    Loader {
        id: barLoader

        active: root.committed && (root.open || root.barShown)
        sourceComponent: BarWindow {}
    }

    Loader {
        id: overlayLoader

        active: root.overlayActive
        sourceComponent: OverlayWindow {}
    }

    // qmllint disable uncreatable-type
    component BarWindow: PanelWindow {
        // qmllint enable uncreatable-type
        id: bar

        function requestClose(): void {
            gameBar.close();
        }

        screen: root.screen
        visible: root.committed && (root.open || root.barShown)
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

        GameBar {
            id: gameBar

            anchors.fill: parent
            services: root.services
            screen: root.screen
            focus: true
            onDismissed: root.dismiss()
            onClosed: root.barShown = false
        }
    }

    // qmllint disable uncreatable-type
    component OverlayWindow: PanelWindow {
        // qmllint enable uncreatable-type
        screen: root.screen
        visible: root.overlayActive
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
            item: recordStrip.strip
        }

        RecordOverlay {
            id: recordStrip

            anchors.fill: parent
            services: root.services
            screen: root.screen
        }
    }
}
