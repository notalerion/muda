// SPDX-License-Identifier: GPL-3.0-or-later
// A panel that a key opens: one card in the middle, at the top or at the bottom of the screen.
// Caelestia's own look uses it too: tokens.plain gives its font, corners and icons.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    required property string slot
    required property Component card
    property string side: "" // "", "top" or "bottom"
    // Small ones leave the keyboard and the rest of the screen alone
    property bool passive: false
    // Under the magnifier: how much, and where the pointer is (0 to 1). The card stays in the part that is seen
    property real zoom: 1
    property point seen: Qt.point(0.5, 0.5)
    // Off while something is written into the window below
    property bool keyboard: true

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: `muda-proto-${root.slot}-nothing`
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""
    property bool open: false
    readonly property bool visible: Boolean((winLoader.item as PanelWindow)?.visible)
    readonly property bool backingWindowVisible: Boolean((winLoader.item as PanelWindow)?.backingWindowVisible)
    readonly property real width: (winLoader.item as PanelWindow)?.width || (root.screen?.width ?? 1920)
    readonly property real height: (winLoader.item as PanelWindow)?.height || (root.screen?.height ?? 1080)
    readonly property bool hovered: Boolean((winLoader.item as KeyWindow)?.frameHovered)
    readonly property alias theme: colours

    function dismiss(): void {
        root.bus.close(root.slot, root.screenName);
    }

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    GlyphTheme {
        id: colours

        tokens: root.tokens
        services: root.services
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

    Loader {
        id: winLoader

        active: root.committed && root.open
        sourceComponent: KeyWindow {}
    }

    // qmllint disable uncreatable-type
    component KeyWindow: PanelWindow {
        // qmllint enable uncreatable-type
        id: win

        readonly property bool frameHovered: frameHover.hovered

        screen: root.screen
        visible: root.committed && root.open
        color: "transparent"
        mask: root.passive ? small : null

        WlrLayershell.namespace: root.surfaceNamespace
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: root.passive ? ExclusionMode.Normal : ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: root.open && root.keyboard && !root.passive ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        Rectangle {
            anchors.fill: parent
            visible: !root.passive && !root.tokens?.plain
            color: colours.fade(colours.bg, root.side ? 0.35 : 0.78)
        }

        Region {
            id: small

            x: frame.x
            y: frame.y
            width: frame.width * frame.scale
            height: frame.height * frame.scale
        }

        MouseArea {
            anchors.fill: parent
            enabled: !root.passive
            onClicked: root.dismiss()
        }

        Rectangle {
            id: frame

            x: win.width * root.seen.x * (1 - scale) + (win.width - width) / 2 * scale
            scale: 1 / root.zoom
            transformOrigin: Item.TopLeft
            y: root.side === "top" ? (root.screen?.height ?? win.height) * root.seen.y * (1 - scale) + 24 * scale : root.side === "bottom" ? parent.height - height - 48 : (parent.height - height) / 2
            width: content.width
            height: content.height
            radius: root.tokens?.plain ? 25 : Math.min(44, height / 2)
            color: colours.s1
            border.width: root.tokens?.plain ? 0 : 1
            border.color: colours.s2

            HoverHandler {
                id: frameHover
            }

            // A click on an empty place is not a click beside it
            MouseArea {
                anchors.fill: parent
            }

            Loader {
                id: content

                active: win.visible
                focus: true
                sourceComponent: root.card
            }
        }
    }
}
