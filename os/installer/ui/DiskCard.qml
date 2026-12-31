// SPDX-License-Identifier: GPL-3.0-or-later
// From: os/installer/ui/Main.qml, moved as it was
import QtQuick

Choice {
    id: card

    required property var app
    required property var modelData

    title: `${modelData.name}, ${card.app.human(modelData.size)}`
    text: `${T.tr(modelData.how)}. ${card.app.content(modelData)}`

    Column {
        width: parent.width
        spacing: 4

        Words {
            visible: card.off
            width: parent.width
            text: T.tr(card.modelData.whole || card.modelData.beside)
            color: "#a5a5aa"
            font.pixelSize: 14
        }
        Words {
            text: T.tr("Serial number %1", card.modelData.serial || "–")
            color: "#8f8f94"
            font.pixelSize: 12
        }
    }
}
