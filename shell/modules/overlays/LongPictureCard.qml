// SPDX-License-Identifier: GPL-3.0-or-later
// A frame around the part that is taken and, beside it, how long the picture is. Enter and Escape: hypr/hyprland/long_picture_keys.lua
// From: CodesCard.qml, its window and card
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.I18n
import qs.modules.look
import qs.pieces

LazyLoader {
    id: root

    required property var longPicture

    active: root.longPicture.running

    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: window

        readonly property int gap: 12
        readonly property rect marked: root.longPicture.wanted?.area ?? Snip.NONE
        readonly property size room: Qt.size(window.screen?.width ?? 1280, window.screen?.height ?? 720)
        readonly property rect wanted: Qt.rect(window.marked.x - (window.screen?.x ?? 0), window.marked.y - (window.screen?.y ?? 0), window.marked.width, window.marked.height)
        readonly property var beside: Snip.placeBeside(window.wanted, Qt.size(card.width, card.height), window.room, window.gap)
        readonly property rect shortened: Qt.rect(window.wanted.x, window.wanted.y, window.wanted.width, window.room.height - card.height - 2 * window.gap - window.wanted.y)
        readonly property rect part: window.beside ? window.wanted : window.shortened
        readonly property point place: window.beside ?? Qt.point(window.gap, window.room.height - card.height - window.gap)

        screen: Quickshell.screens.find(s => Snip.has(s, window.marked.x + window.marked.width / 2, window.marked.y + window.marked.height / 2)) ?? Quickshell.screens[0]
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        mask: Region {
            item: card
        }
        WlrLayershell.namespace: "muda-long-picture"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Component.onCompleted: root.longPicture.begin(Snip.onDesktop(window.part, window.screen))

        Rectangle {
            x: window.part.x - 4
            y: window.part.y - 4
            width: window.part.width + 8
            height: window.part.height + 8
            color: "transparent"
            border.width: 2
            border.color: root.longPicture.unsure ? Look.bad : Look.accent
        }

        Rectangle {
            id: card

            x: window.place.x
            y: window.place.y
            width: 320
            height: length.height + hint.height + buttons.height + 56
            radius: Look.windows ? 8 : 24
            color: Look.bg
            border.width: 1
            border.color: Look.fieldLine

            LookText {
                id: length

                x: 16
                y: 16
                width: parent.width - 32
                text: Tr.tr("%1 pixels long").arg(root.longPicture.rows)
                font.family: Look.titleFont
                font.pixelSize: Look.nothing ? 26 : 20
                font.weight: Look.nothing ? Font.Black : Font.DemiBold
                wrapMode: Text.NoWrap
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 12
            }

            FontMetrics {
                id: letters

                font: hint.font
            }

            LookText {
                id: hint

                x: 16
                anchors.top: length.bottom
                anchors.topMargin: 8
                width: parent.width - 32
                height: Math.ceil(letters.lineSpacing * 3)
                maximumLineCount: 3
                elide: Text.ElideRight
                soft: !root.longPicture.unsure
                text: ({
                        lost: Tr.tr("It does not fit on: too fast, or something in it moves. Scroll back a little. What is there is kept"),
                        full: Tr.tr("It cannot get longer. Saving the picture"),
                        saving: Tr.tr("Saving the picture")
                    })[root.longPicture.state] ?? (root.longPicture.unsure ? Tr.tr("A part may be missing here, scroll slower") : Tr.tr("Scroll slowly through the page. Enter ends it, Escape drops it"))
            }

            Row {
                id: buttons

                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.top: hint.bottom
                anchors.topMargin: 16
                spacing: 8
                enabled: !["full", "saving"].includes(root.longPicture.state)

                LookButton {
                    text: Tr.tr("Cancel")
                    onClicked: root.longPicture.drop()
                }
                LookButton {
                    primary: true
                    text: Tr.tr("Done")
                    onClicked: root.longPicture.finish()
                }
            }
        }
    }
}
