// SPDX-License-Identifier: GPL-3.0-or-later
// From: NotifActions.qml
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

ColumnLayout {
    id: root

    required property var sender
    required property color fillColour
    required property color textColour
    readonly property var offer: NoticeSenders.offer(root.sender)

    spacing: Tokens.spacing.extraSmall

    StyledText {
        Layout.fillWidth: true
        visible: text !== ""
        text: root.offer.words
        color: root.textColour
        elide: Text.ElideRight
    }

    Repeater {
        model: 2

        TextButton {
            id: choice

            required property int index
            readonly property var button: root.offer.buttons[choice.index] ?? null

            Layout.fillWidth: true
            visible: choice.button !== null
            isRound: true
            shapeMorph: true
            inactiveColour: root.fillColour
            inactiveOnColour: root.textColour
            text: choice.button?.text ?? ""
            onClicked: NoticeSenders.choose(root.sender.id, choice.button.part)

            label.anchors.left: choice.left
            label.anchors.right: choice.right
            label.anchors.verticalCenter: choice.verticalCenter
            label.anchors.centerIn: undefined
            label.anchors.margins: Tokens.padding.medium
            label.horizontalAlignment: Text.AlignHCenter
            label.elide: Text.ElideRight
        }
    }
}
