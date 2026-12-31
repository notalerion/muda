// SPDX-License-Identifier: GPL-3.0-or-later
// A box of the Game Bar: icon, name and cross, moved by its title
import QtQuick
import "../../../styles/windows"

Item {
    id: root

    signal shut

    required property string icon
    required property string title
    default property alias rows: body.data

    height: body.implicitHeight + 40 + 16

    WRectangularShadow {
        target: face
    }

    Rectangle {
        id: face

        anchors.fill: parent
        radius: Looks.radius.large
        color: Looks.colors.bg0Base
        border.width: 1
        border.color: Looks.colors.bg2Border
    }

    MouseArea {
        anchors.fill: parent
    }

    MouseArea {
        width: parent.width
        height: 32
        drag.target: root
        drag.minimumX: 0
        drag.maximumX: root.parent.width - root.width
        drag.minimumY: 0
        drag.maximumY: root.parent.height - 40
    }

    FluentIcon {
        x: 12
        y: 10
        icon: root.icon
        genuine: true
        implicitSize: 14
    }

    WText {
        x: 34
        height: 34
        text: root.title
    }

    WToolbarIconButton {
        anchors.right: parent.right
        anchors.margins: 4
        y: 4
        implicitWidth: 28
        implicitHeight: 28
        icon.name: "dismiss"
        genuine: false
        size: 14
        onClicked: root.shut()
    }

    Column {
        id: body

        x: 16
        y: 40
        width: root.width - 32
        spacing: 14
    }
}
