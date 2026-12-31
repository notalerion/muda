// SPDX-License-Identifier: GPL-3.0-or-later
// The layouts under the maximize button. hypr/hyprland/snap.lua says when the pointer rests there and when it leaves.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/windows"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var services
    required property var place

    readonly property int shade: 24
    readonly property int fromTitle: 6
    readonly property int fromEdge: 8
    readonly property int longerThanRest: 500

    signal done()

    function leave(now: bool): void {
        if (hand.hovered)
            return;
        if (now)
            root.done();
        else
            away.restart();
    }

    function within(at: real, size: real, room: real): real {
        return Math.round(Math.max(root.fromEdge, Math.min(at, room - size - root.fromEdge))) - root.shade;
    }

    onPlaceChanged: away.stop()

    color: "transparent"
    implicitWidth: card.width + 2 * root.shade
    implicitHeight: card.height + 2 * root.shade

    anchors {
        top: true
        left: true
    }
    margins {
        left: root.within((root.place?.x ?? 0) - card.width / 2, card.width, root.screen?.width ?? 0)
        top: root.within((root.place?.y ?? 0) + root.fromTitle, card.height, root.screen?.height ?? 0)
    }

    WlrLayershell.namespace: "muda-proto-snap-rest-windows"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region {
        item: card
    }

    Timer {
        id: away

        interval: root.longerThanRest
        onTriggered: root.done()
    }

    SnapLayoutPicker {
        id: card

        x: root.shade
        y: root.shade
        width: implicitWidth
        height: implicitHeight
        services: root.services
        titled: false
        portrait: (root.screen?.height ?? 0) > (root.screen?.width ?? 0)
        onZoneSelected: zone => {
            const address = root.place?.address ?? "";
            root.services?.wm?.focusWindow?.(address);
            root.services?.wm?.snapWindow?.(address, zone);
            root.done();
        }
        onCloseRequested: root.done()

        HoverHandler {
            id: hand

            onHoveredChanged: {
                if (hand.hovered)
                    away.stop();
                else
                    away.restart();
            }
        }
    }
}
