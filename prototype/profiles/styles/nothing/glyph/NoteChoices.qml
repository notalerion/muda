// SPDX-License-Identifier: GPL-3.0-or-later
// From: the buttons of NoteCard.qml
pragma ComponentBehavior: Bound

import QtQuick

Flow {
    id: root

    property var note: null
    readonly property var sender: root.note?.sender ?? null
    readonly property var service: Theme.services?.notifications ?? null
    readonly property var offer: root.service?.offerFor(root.sender) ?? { words: "", buttons: [] }
    readonly property var copies: root.service?.copiesOf(root.note) ?? []

    topPadding: 10
    spacing: 8

    Lb {
        width: root.width
        visible: text !== ""
        elide: Text.ElideRight
        text: root.offer.words
        px: 10
        color: Theme.fg
    }

    Repeater {
        model: 2

        Choice {
            required property int index
            readonly property var button: root.offer.buttons[index] ?? null

            text: button?.text ?? ""
            onTapped: root.service.chooseSender(root.sender.id, button.part)
        }
    }

    Repeater {
        model: 2

        Choice {
            required property int index
            readonly property var copy: root.copies[index] ?? null

            text: copy?.text ?? ""
            onTapped: root.service.copy(root.note, copy.what)
        }
    }

    component Choice: Rectangle {
        id: choice

        property string text: ""

        signal tapped

        visible: choice.text !== ""
        width: Math.min(words.implicitWidth + 28, root.width)
        height: 32
        radius: Theme.corner(16)
        color: Theme.s3

        Lb {
            id: words

            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - 16)
            elide: Text.ElideRight
            text: choice.text
            px: 10
            color: Theme.fg
        }

        Tap {
            onTapped: choice.tapped()
        }
    }
}
