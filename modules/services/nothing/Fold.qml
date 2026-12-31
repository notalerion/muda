// SPDX-License-Identifier: GPL-3.0-or-later
// From: ServiceRow.qml and PortRow.qml. One line that opens where it is
import QtQuick

Item {
    id: root

    property var ui: null
    property string ident: ""
    property bool open: false
    property int lineHeight: 52
    property int indent: 36
    property Component more: null
    readonly property var model: ui.model
    readonly property bool wide: width >= 560
    default property alias line: line.data
    signal used

    height: lineHeight + (open ? below.height : 0)
    clip: true

    Behavior on height {
        enabled: root.ui.settled

        NumberAnimation {
            duration: root.ui.time(160)
            easing.type: Easing.OutCubic
        }
    }

    MouseArea {
        width: parent.width
        height: root.lineHeight
        onClicked: root.used()
    }

    Item {
        id: line

        width: parent.width
        height: root.lineHeight
    }

    Loader {
        id: below

        x: root.indent
        y: root.lineHeight
        width: parent.width - x - 14
        height: item ? (item as Item).implicitHeight + 18 : 0
        active: root.open && root.more !== null
        sourceComponent: root.more
    }
}
