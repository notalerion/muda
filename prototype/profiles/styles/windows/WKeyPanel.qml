// SPDX-License-Identifier: GPL-3.0-or-later
// A panel that a key opens, above the taskbar ("bottom", "right"), in the middle or at the top
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    required property string slot
    required property Component card
    property string side: "bottom"
    // Small ones leave the keyboard and the rest of the screen alone
    property bool passive: false
    // Under the magnifier: how much, and where the pointer is (0 to 1). The card stays in the part that is seen
    property real zoom: 1
    property point seen: Qt.point(0.5, 0.5)
    // Off while something is written into the window below
    property bool keyboard: true

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""
    property bool open: false
    property bool panelAlive: false

    function dismiss(): void {
        root.bus.close(root.slot, root.screenName);
    }

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    Component.onCompleted: Looks.sync(root.tokens, root.services, root.bus)
    onTokensChanged: Looks.sync(root.tokens, root.services, root.bus)
    onOpenChanged: {
        if (root.open)
            root.panelAlive = true;
    }

    // Until the panel has gone again
    visible: root.committed && (root.open || root.panelAlive)
    color: "transparent"
    mask: root.passive ? small : whole

    WlrLayershell.namespace: `muda-proto-${root.slot}-windows`
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Normal
    WlrLayershell.keyboardFocus: root.open && root.keyboard && !root.passive ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    Region {
        id: whole

        width: root.open ? root.width : 0
        height: root.open ? root.height : 0
    }

    Region {
        id: small

        readonly property Item frameItem: frameLoader.item

        x: frameItem ? frameItem.x : 0
        y: frameItem ? frameItem.y : 0
        width: frameItem ? frameItem.width * frameItem.scale : 0
        height: frameItem ? frameItem.height * frameItem.scale : 0
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== root.slot || (screenName !== "" && screenName !== root.screenName))
                return;
            if (isOpen && root.services.session?.locked)
                root.dismiss();
            else
                root.open = isOpen;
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
        enabled: root.visible && !root.passive
        onClicked: root.dismiss()
    }

    Backdrop {
        screen: root.screen
        bus: root.bus
        slot: root.slot
        wholeScreen: true
        open: root.committed && root.open && !root.passive
        onPressed: root.dismiss()
    }

    Loader {
        id: frameLoader

        active: root.committed && (root.open || root.panelAlive)

        sourceComponent: WPane {
            id: frame

            property real away: 1

            Component.onCompleted: {
                if (root.open)
                    frame.away = 0;
            }

            Connections {
                target: root

                function onOpenChanged(): void {
                    frame.away = root.open ? 0 : 1;
                }
            }

            onAwayChanged: {
                if (!root.open && frame.away >= 0.999)
                    root.panelAlive = false;
            }

            x: root.side === "right" ? root.width - width - 12 : root.width * root.seen.x * (1 - scale) + (root.width - width) / 2 * scale
            scale: 1 / root.zoom
            transformOrigin: Item.TopLeft
            y: root.side === "top" ? (root.screen?.height ?? root.height) * root.seen.y * (1 - scale) + (12 - 24 * frame.away) * scale : root.side === "middle" ? (root.height - height) / 2 + 12 * frame.away : root.height - height - 12 + 32 * frame.away
            opacity: 1 - frame.away
            focus: true
            contentItem: content

            Behavior on away {
                NumberAnimation {
                    duration: root.open ? 200 : 120
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: root.open ? [0, 0, 0, 1, 1, 1] : [1, 0, 1, 1, 1, 1]
                }
            }

            Loader {
                id: content

                active: true
                focus: true
                sourceComponent: root.card
            }
        }
    }
}
