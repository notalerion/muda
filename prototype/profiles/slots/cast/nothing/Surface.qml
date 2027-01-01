// SPDX-License-Identifier: GPL-3.0-or-later
// Win + K: the televisions that can show this screen. The default style uses it too.
// From: slots/project/nothing/Surface.qml
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing"

KeyPanel {
    id: root

    readonly property var cast: root.services.cast

    slot: "cast"

    component Choice: KeyChoice {
        tokens: root.tokens
        theme: root.theme
        height: 48
        px: 12
    }

    card: Column {
        id: card

        width: 400
        padding: 20
        spacing: 14
        focus: true
        Component.onCompleted: root.cast.hold(true)
        Component.onDestruction: root.cast?.hold(false)
        Keys.onPressed: event => event.accepted = root.cast.pressed(event)

        KeyIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            tokens: root.tokens
            theme: root.theme
            name: "tv"
            symbol: "cast"
            size: 28
            lit: false
            button: false
        }

        KeyText {
            anchors.horizontalCenter: parent.horizontalCenter
            tokens: root.tokens
            text: root.tr("Show the screen on a television")
            color: root.theme.fg
            px: 14
        }

        KeyText {
            x: card.padding
            width: card.width - 2 * card.padding
            visible: text !== ""
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            tokens: root.tokens
            text: root.cast.sentence
            color: root.theme.grey
            px: 11
        }

        ListView {
            id: list

            x: card.padding
            width: card.width - 2 * card.padding
            height: Math.min(contentHeight, 320)
            visible: count > 0
            clip: true
            spacing: 8
            model: root.cast.choices
            currentIndex: root.cast.current

            delegate: Choice {
                id: choice

                required property var modelData
                required property int index

                width: list.width
                lit: root.cast.current === choice.index
                label: choice.modelData.name
                onPressed: root.cast.start(choice.modelData.id)
            }
        }

        Choice {
            x: card.padding
            width: card.width - 2 * card.padding
            visible: root.cast.action !== ""
            lit: true
            label: root.cast.action
            onPressed: root.cast.press()
        }
    }
}
