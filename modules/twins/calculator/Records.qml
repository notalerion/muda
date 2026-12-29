// SPDX-License-Identifier: GPL-3.0-or-later
// History and memory
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var ui: null
    property var pad: null
    property string page: "history"
    property bool tabs: false
    readonly property bool past: page === "history"
    readonly property var entries: {
        void root.pad.turn;
        return root.past ? root.pad.calc.history.slice() : root.pad.calc.memory.slice();
    }
    signal picked

    Row {
        visible: root.tabs
        x: 8
        y: 6

        Repeater {
            model: [["history", root.ui.tr("History")], ["memory", root.ui.tr("Memory")]]

            Item {
                id: tab

                required property var modelData

                width: tabText.implicitWidth + 24
                height: 36

                Words {
                    id: tabText

                    anchors.centerIn: parent
                    ui: root.ui
                    size: 14
                    strong: root.page === tab.modelData[0]
                    text: tab.modelData[1]
                }

                Rectangle {
                    visible: root.page === tab.modelData[0]
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    width: 16
                    height: 3
                    radius: 1.5
                    color: root.ui.accentColor
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.page = tab.modelData[0]
                }
            }
        }
    }

    Words {
        visible: root.entries.length === 0
        x: 16
        y: root.tabs ? 56 : 16
        width: parent.width - 32
        wrapMode: Text.Wrap
        ui: root.ui
        size: 14
        text: root.past ? root.ui.tr("There's no history yet.") : root.ui.tr("There's nothing saved in memory.")
    }

    ListView {
        anchors.fill: parent
        anchors.topMargin: root.tabs ? 48 : 8
        anchors.bottomMargin: 44
        clip: true
        model: root.entries
        boundsBehavior: Flickable.StopAtBounds

        delegate: Rectangle {
            id: entry

            required property var modelData
            required property int index

            x: 4
            width: ListView.view.width - 8
            height: root.past ? 68 : 56
            radius: 4
            color: entryMouse.containsMouse ? root.ui.hover : "transparent"

            Words {
                visible: root.past
                y: 8
                width: parent.width - 12
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideLeft
                ui: root.ui
                size: 14
                color: root.ui.dim
                text: entry.modelData.line ?? ""
            }

            Words {
                y: root.past ? 28 : 12
                width: parent.width - 12
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideLeft
                ui: root.ui
                size: 24
                strong: true
                text: root.pad.calc.pretty(root.past ? entry.modelData.t : root.pad.calc.plain(entry.modelData), root.pad.point, root.pad.group)
            }

            MouseArea {
                id: entryMouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: {
                    if (root.past)
                        root.pad.calc.recallHistory(entry.index);
                    else
                        root.pad.calc.remember("recall", entry.index);
                    root.pad.turn++;
                    root.picked();
                }
            }
        }
    }

    IconButton {
        visible: root.entries.length > 0
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 6
        ui: root.ui
        iconName: "delete"
        onClicked: {
            if (root.past)
                root.pad.calc.history = [];
            else
                root.pad.calc.remember("clear");
            root.pad.turn++;
        }
    }
}
