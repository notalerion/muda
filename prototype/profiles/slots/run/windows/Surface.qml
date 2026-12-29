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

    function dismiss(): void {
        root.bus.close("run", root.screenName);
    }

    Component.onCompleted: Looks.sync(root.tokens, root.services, root.bus)
    onTokensChanged: Looks.sync(root.tokens, root.services, root.bus)

    // Until the panel has gone down again
    visible: root.committed && (root.open || content.item !== null)
    color: "transparent"

    WlrLayershell.namespace: "muda-proto-run-windows"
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
            if (slot !== "run" || (screenName !== "" && screenName !== root.screenName))
                return;
            if (isOpen && root.services.session?.locked) {
                root.dismiss();
                return;
            }
            root.open = isOpen;
            if (!isOpen)
                (content.item as RunContent)?.close();
        }
    }

    Connections {
        target: root.services.session ?? null

        function onLockedChanged(): void {
            if (root.services.session.locked && root.open)
                root.dismiss();
        }
    }

    // Windows keeps the box when the click goes beside it; here it would hold the keyboard
    MouseArea {
        anchors.fill: parent
        onClicked: root.dismiss()
    }

    Loader {
        id: content

        property bool shown: false

        anchors.fill: parent
        focus: true
        active: root.committed && (root.open || content.shown)
        onLoaded: content.shown = true

        sourceComponent: RunContent {
            services: root.services
            focus: true
            onDismissed: root.dismiss()
            onClosed: content.shown = false
        }
    }
}
