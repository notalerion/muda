// SPDX-License-Identifier: GPL-3.0-or-later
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
    readonly property string screenName: root.screen ? root.screen.name : ""

    property bool open: false
    // Beside the button that opened it, else in the middle
    property var place: null

    function dismiss(): void {
        root.bus.close("clipboard", root.screenName);
    }

    Component.onCompleted: Looks.sync(root.tokens, root.services, root.bus)
    onTokensChanged: Looks.sync(root.tokens, root.services, root.bus)

    // Until the panel has gone down again
    visible: root.committed && (root.open || content.item !== null)
    color: "transparent"

    mask: Region {
        width: root.open ? root.width : 0
        height: root.open ? root.height : 0
    }

    WlrLayershell.namespace: "muda-proto-clipboard-windows"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Normal
    // The window gets the keyboard back at once, before the panel is gone
    WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "clipboard" || (screenName !== "" && screenName !== root.screenName))
                return;
            const place = root.services.clipboard.takePlace();
            if (isOpen)
                root.place = place;
            if (isOpen && root.services.session?.locked) {
                root.dismiss();
                return;
            }
            root.open = isOpen;
            if (!isOpen)
                (content.item as ClipboardContent)?.close();
        }
    }

    Connections {
        target: root.services.session ?? null

        function onLockedChanged(): void {
            if (root.services.session.locked && root.open)
                root.dismiss();
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.dismiss()
    }

    Backdrop {
        screen: root.screen
        bus: root.bus
        slot: "clipboard"
        wholeScreen: true
        open: root.committed && root.open
        onPressed: root.dismiss()
    }

    Loader {
        id: content

        property bool shown: false

        x: Math.max(0, Math.min(parent.width - width, (root.place?.x ?? parent.width / 2) - width / 2))
        anchors.bottom: parent.bottom
        focus: true
        active: root.committed && (root.open || content.shown)
        onLoaded: content.shown = true

        sourceComponent: ClipboardContent {
            services: root.services
            focus: true
            onDismissed: root.dismiss()
            onClosed: content.shown = false
        }
    }
}
