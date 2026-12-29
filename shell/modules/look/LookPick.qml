// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// A line whose value opens as a list below it: options [{ id, name }]
Column {
    id: root

    property string title: ""
    property string icon: ""
    property string value: ""
    property string empty: ""
    property var options: []
    property bool open: false

    signal picked(id: string)

    spacing: 4

    LookRow {
        width: parent.width
        title: root.title
        icon: root.icon
        onClicked: root.open = !root.open

        LookText {
            soft: true
            anchors.verticalCenter: parent.verticalCenter
            text: root.options.find(o => o.id === root.value)?.name ?? root.empty
        }
        LookIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: "chevron_down"
            size: 14
            rotation: root.open ? 180 : 0
        }
    }
    Flow {
        visible: root.open
        width: parent.width
        spacing: 6
        bottomPadding: 8

        Repeater {
            model: root.open ? root.options : []

            LookButton {
                required property var modelData

                text: modelData.name
                primary: modelData.id === root.value
                onClicked: {
                    root.open = false;
                    root.picked(modelData.id);
                }
            }
        }
    }
}
