// SPDX-License-Identifier: GPL-3.0-or-later
// "Select a default app for .txt files": fitting programs first, then all others that take files.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "../kit"

Rectangle {
    id: root

    property var ui: null
    property string title: ""
    property string answer: ""
    property var suggested: []
    property var others: []
    property int chosen: 0
    readonly property var apps: suggested.concat(others)
    signal picked(app: var)

    function show(found: var): void {
        root.suggested = found.apps;
        root.others = found.others;
        root.chosen = 0;
        root.visible = true;
        list.positionViewAtBeginning();
        list.forceActiveFocus();
    }

    function take(): void {
        const app = root.apps[root.chosen];
        root.visible = false;
        if (app)
            root.picked(app);
    }

    anchors.fill: parent
    visible: false
    color: "#4d000000"

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.visible = false
        onWheel: wheel => wheel.accepted = true
    }

    Rectangle {
        anchors.centerIn: parent
        width: parent.width - 24
        height: parent.height - 56
        radius: 8
        color: root.ui.menu
        border.color: root.ui.stroke

        MouseArea {
            anchors.fill: parent
        }

        Words {
            id: heading

            x: 20
            y: 18
            width: parent.width - 40
            ui: root.ui
            size: 18
            strong: true
            wrapMode: Text.Wrap
            text: root.title
        }

        ListView {
            id: list

            anchors.top: heading.bottom
            anchors.topMargin: 6
            anchors.bottom: foot.top
            x: 12
            width: parent.width - 18
            clip: true
            model: root.apps
            reuseItems: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: Bar { ui: root.ui }
            Keys.onUpPressed: root.chosen = Math.max(0, root.chosen - 1)
            Keys.onDownPressed: root.chosen = Math.min(root.apps.length - 1, root.chosen + 1)
            Keys.onReturnPressed: root.take()
            Keys.onEscapePressed: root.visible = false

            delegate: Item {
                id: row

                required property var modelData
                required property int index
                readonly property string head: index === root.suggested.length ? root.ui.tr("More options") : index === 0 ? root.ui.tr("Suggested apps") : ""

                width: list.width - 10
                height: head ? 74 : 44

                Words {
                    x: 8
                    y: 8
                    visible: row.head !== ""
                    ui: root.ui
                    size: 14
                    strong: true
                    text: row.head
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 42
                    radius: 4
                    color: root.chosen === row.index || rowMouse.containsMouse ? root.ui.hover : "transparent"

                    Rectangle {
                        visible: root.chosen === row.index
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: 16
                        radius: 1.5
                        color: root.ui.accentColor
                    }

                    Image {
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: 24
                        height: 24
                        sourceSize: Qt.size(48, 48)
                        asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
                        source: root.ui.picture([row.modelData.icon, "application-x-executable"])
                    }

                    Words {
                        x: 48
                        width: parent.width - 56
                        anchors.verticalCenter: parent.verticalCenter
                        ui: root.ui
                        size: 14
                        text: row.modelData.name
                    }

                    MouseArea {
                        id: rowMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.chosen = row.index
                        onDoubleClicked: root.take()
                    }
                }
            }
        }

        Rectangle {
            id: foot

            anchors.bottom: parent.bottom
            anchors.bottomMargin: 1
            x: 1
            width: parent.width - 2
            height: 62
            bottomLeftRadius: 7
            bottomRightRadius: 7
            color: root.ui.base

            Rectangle {
                anchors.centerIn: parent
                width: parent.width - 36
                height: 30
                radius: 4
                color: root.ui.accentColor
                opacity: root.apps.length === 0 ? 0.4 : setMouse.pressed ? 0.8 : setMouse.containsMouse ? 0.9 : 1

                Words {
                    anchors.centerIn: parent
                    ui: root.ui
                    size: 14
                    text: root.answer
                    color: root.ui.accentInk
                }

                MouseArea {
                    id: setMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.take()
                }
            }
        }
    }
}
