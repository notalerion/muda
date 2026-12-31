// SPDX-License-Identifier: GPL-3.0-or-later
// The page of a classic dialog and the tabs on its upper edge
// New: properties.qml and system.qml each had it
import QtQuick
import "../kit"

Rectangle {
    id: root

    required property var ui

    function turn(event: KeyEvent): void {
        if (!(event.modifiers & Qt.ControlModifier) || (event.key !== Qt.Key_Tab && event.key !== Qt.Key_Backtab))
            return;
        const tabs = root.ui.tabs;
        const at = tabs.findIndex(t => t.id === root.ui.shown);
        root.ui.tab = tabs[(at + (event.key === Qt.Key_Tab ? 1 : tabs.length - 1)) % tabs.length].id;
        event.accepted = true;
    }

    x: 7
    y: 27
    width: parent.width - 14
    height: parent.height - 27 - 39
    color: root.ui.sheet.page
    border.color: root.ui.sheet.line

    Row {
        x: 2
        y: -21

        Repeater {
            model: root.ui.tabs

            Item {
                id: tab

                required property var modelData
                readonly property bool on: root.ui.shown === modelData.id

                width: words.implicitWidth + 13
                height: 22
                z: on ? 1 : 0

                Rectangle {
                    x: tab.on ? -2 : 0
                    y: tab.on ? -2 : 0
                    width: parent.width + (tab.on ? 4 : 1)
                    height: tab.on ? 25 : 22
                    topLeftRadius: 3
                    topRightRadius: 3
                    color: tab.on ? root.ui.sheet.page : mouse.containsMouse ? root.ui.sheet.buttonHover : root.ui.base
                    border.color: root.ui.sheet.line
                }

                Rectangle {
                    id: seamToThePage

                    visible: tab.on
                    x: -1
                    y: 20
                    width: parent.width + 2
                    height: 4
                    color: root.ui.sheet.page
                }

                Words {
                    id: words

                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: tab.on ? -1 : 0
                    ui: root.ui
                    text: tab.modelData.text
                }

                MouseArea {
                    id: mouse

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.ui.tab = tab.modelData.id
                }
            }
        }
    }
}
