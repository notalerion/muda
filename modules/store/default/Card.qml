// SPDX-License-Identifier: GPL-3.0-or-later
// One program in a row or a grid: a press opens its page
import QtQuick
import "parts" as Parts

Parts.Pressable {
    id: root

    property var model: null
    property string ident: ""
    readonly property var app: model.appById[ident] ?? null

    implicitWidth: 280
    implicitHeight: 128
    radius: pressed ? 16 : 24
    color: Qt.tint(look.tone("surfaceContainer", "#1c2024", "#ecedf6"), Qt.alpha(look.text, hovered ? 0.06 : 0))
    says: `${app?.name ?? ""}. ${model.summaryOf(ident)}`
    onClicked: model.visit("app", ident)

    Behavior on radius {
        NumberAnimation {
            duration: root.look.time(150)
        }
    }

    Picture {
        x: 16
        y: 16
        width: 56
        height: 56
        look: root.look
        source: root.app?.icon ?? ""
        letter: root.app?.name ?? ""
    }

    Column {
        x: 86
        y: 14
        width: parent.width - x - 16
        spacing: 2

        Parts.Words {
            width: parent.width
            look: root.look
            strong: true
            font.pixelSize: 16
            text: root.app?.name ?? ""
        }

        Parts.Words {
            width: parent.width
            look: root.look
            color: root.look.dim
            font.pixelSize: 13
            wrapMode: Text.Wrap
            maximumLineCount: 2
            text: root.model.summaryOf(root.ident)
        }
    }

    // Nobody checks these: said wherever one can be installed
    Parts.Words {
        visible: root.app?.source === "aur"
        x: 18
        anchors.verticalCenter: get.verticalCenter
        width: get.x - x - 8
        look: root.look
        color: root.look.bad
        font.pixelSize: 12
        text: root.model.sourceName("aur")
    }

    Get {
        id: get

        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 14
        model: root.model
        look: root.look
        ident: root.ident
    }
}
