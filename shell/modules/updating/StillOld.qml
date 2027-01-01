// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.look

Column {
    id: root

    required property var old
    readonly property var programs: root.old?.programs ?? []
    readonly property int rowHeight: Look.buttonHeight + 8
    readonly property int mostRows: 5

    spacing: 8
    visible: line.text !== "" || trouble.text !== ""

    LookText {
        id: line

        width: parent.width
        maximumLineCount: 4
        elide: Text.ElideRight
        visible: text !== ""
        text: root.old?.text ?? ""
    }
    Flickable {
        id: list

        width: parent.width
        height: Math.min(root.programs.length, root.mostRows) * root.rowHeight
        contentHeight: root.programs.length * root.rowHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            Repeater {
                model: root.programs

                Item {
                    id: program

                    required property var modelData

                    width: list.width
                    height: root.rowHeight

                    LookText {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - button.width - 16
                        wrapMode: Text.NoWrap
                        elide: Text.ElideRight
                        text: program.modelData.name
                    }
                    LookButton {
                        id: button

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.old.buttonText(program.modelData.pid)
                        onClicked: root.old.press(program.modelData)
                        onActiveFocusChanged: {
                            if (activeFocus)
                                list.contentY = Math.max(program.y + program.height - list.height, Math.min(list.contentY, program.y));
                        }
                    }
                }
            }
        }
    }
    LookText {
        id: trouble

        width: parent.width
        visible: text !== ""
        color: Look.bad
        text: root.old?.trouble ?? ""
    }
}
