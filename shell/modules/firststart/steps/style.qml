// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.firststart
import qs.modules.look

Row {
    id: page

    required property FirstStart start
    readonly property string now: page.start.styles.activeProfile
    readonly property bool known: page.start.styles.profiles.length > 0

    spacing: 14

    Repeater {
        model: [
            { name: "none", file: "default", title: "Caelestia", sub: Tr.tr("Soft and round, takes its colors from your wallpaper") },
            { name: "nothing", file: "nothing", title: "Nothing", sub: Tr.tr("Black, white, dots and one red") },
            { name: "windows", file: "windows", title: "Windows", sub: Tr.tr("Taskbar, Start and windows where you know them") }
        ].filter(s => s.name === "none" || !page.known || (page.start.styles.findProfile(s.name)?.state ?? "broken") !== "broken")

        LookChoice {
            id: card

            required property var modelData

            picked: card.modelData.name === (page.now || "none")
            width: (parent.width - 28) / 3
            height: page.height
            radius: Look.radius
            color: card.hovered ? Look.cardHover : Look.card
            border.width: card.picked ? 2 : 1
            border.color: card.picked ? Look.button : Look.fieldLine
            onClicked: page.start.styles.switchTo(card.modelData.name)

            LookRing {}

            // A tall part of the real desktop in that style
            Image {
                id: picture

                x: 8
                y: 8
                width: parent.width - 16
                height: parent.height - 122
                source: Qt.resolvedUrl(`../pictures/${card.modelData.file}.webp`)
                sourceSize.height: 700
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            Column {
                x: 14
                anchors.top: picture.bottom
                anchors.topMargin: 12
                width: parent.width - 28
                spacing: 4

                LookText {
                    text: card.modelData.title
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                }
                LookText {
                    width: parent.width
                    soft: true
                    text: card.modelData.sub
                    font.pixelSize: 12
                }
            }
            LookIcon {
                visible: card.picked
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 14
                name: "check"
                color: Look.button
            }
        }
    }
}
