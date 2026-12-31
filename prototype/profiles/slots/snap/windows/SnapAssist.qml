// SPDX-License-Identifier: GPL-3.0-or-later
// The free part after a snap: the other windows as still pictures. hypr/hyprland/snap.lua says where and which,
// and ends it at a key, a press beside it or another window; the keyboard stays with the window just snapped.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/windows"
import "../../altTab/windows"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var services
    required property var place

    readonly property var offered: {
        const byAddress = {};
        for (const w of root.services?.wm?.toplevels ?? [])
            byAddress[String(w.address).replace(/^0x/, "")] = w;
        return (root.place?.windows ?? []).map(a => byAddress[a.replace(/^0x/, "")]).filter(w => w);
    }
    readonly property int gap: 16
    readonly property int columns: Math.max(1, Math.min(Math.ceil(Math.sqrt(root.offered.length)), Math.floor((root.width - root.gap) / (200 + root.gap))))
    readonly property int cardWidth: Math.min(320, Math.floor((root.width - root.gap) / root.columns) - root.gap)
    readonly property int cardHeight: Math.round(root.cardWidth * 0.625) + 32

    // What a card of Alt+Tab asks of the page it lies in
    readonly property bool panelVisible: root.visible
    readonly property int headerHeight: 32
    readonly property QtObject switcher: QtObject {
        readonly property bool pointerMoved: true

        function isChosen(address: string, index: int): bool {
            return false;
        }
        function hover(index: int): void {
        }
        function pick(address: string, index: int): void {
            root.services?.wm?.pickSnapWindow?.(address);
        }
        function closeWindow(address: string, index: int): void {
            root.services?.wm?.closeWindow?.(address);
        }
    }

    visible: root.offered.length > 0
    color: "transparent"
    implicitWidth: root.place?.w ?? 1
    implicitHeight: root.place?.h ?? 1

    anchors {
        top: true
        left: true
    }
    margins {
        left: root.place?.x ?? 0
        top: root.place?.y ?? 0
    }

    WlrLayershell.namespace: "muda-proto-snap-assist-windows"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Rectangle {
        anchors.fill: parent
        radius: Looks.radius.large
        color: Looks.colors.bg0Base

        Flickable {
            anchors.centerIn: parent
            width: cards.width
            height: Math.min(parent.height, cards.height)
            contentHeight: cards.height
            clip: contentHeight > height
            interactive: clip

            Grid {
                id: cards

                padding: root.gap
                spacing: root.gap
                columns: root.columns

                Repeater {
                    model: root.offered

                    delegate: AltTabCard {
                        id: tile

                        required property var modelData

                        content: root
                        entry: ({ win: tile.modelData, cardWidth: root.cardWidth, cardHeight: root.cardHeight, flatIndex: -1 })
                    }
                }
            }
        }
    }
}
