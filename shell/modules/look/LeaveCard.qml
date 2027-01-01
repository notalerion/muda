// SPDX-License-Identifier: GPL-3.0-or-later
// From: shell/profiles/services/StillOpen.qml
import QtQuick
import qs.services

LookCard {
    id: root

    property bool takesKeys: true
    default property alias aboveAnswers: above.data

    implicitWidth: 460
    title: Leaving.title
    about: Leaving.about
    Keys.onEscapePressed: Leaving.cancel()

    Column {
        id: above

        width: parent.width
    }
    Item {
        width: 1
        height: 8
    }
    Flow {
        width: parent.width
        spacing: 8

        Repeater {
            model: Leaving.answers

            LookButton {
                required property var modelData
                required property int index

                primary: index === 0
                activeFocusOnTab: root.takesKeys
                text: modelData.text
                onClicked: modelData.run()
                Keys.onRightPressed: nextItemInFocusChain(true).forceActiveFocus()
                Keys.onLeftPressed: nextItemInFocusChain(false).forceActiveFocus()
                Component.onCompleted: {
                    if (root.takesKeys && index === 0)
                        forceActiveFocus();
                }
            }
        }
    }
}
