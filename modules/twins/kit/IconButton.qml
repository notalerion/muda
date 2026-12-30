// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Rectangle {
    id: root

    property var ui: null
    property string iconName: ""
    property string text: ""
    property string hint: ""
    property int iconSize: 16
    property bool checked: false
    property bool arrow: false
    property color ink: ui.text
    signal clicked

    implicitWidth: text ? label.implicitWidth + (iconName ? 44 : 24) + (arrow ? 16 : 0) : 40 + (arrow ? 14 : 0)
    implicitHeight: 32
    radius: 4
    color: !enabled ? "transparent" : mouse.pressed ? ui.pressed : mouse.containsMouse || checked ? ui.hover : "transparent"

    Icon {
        visible: root.iconName !== ""
        x: root.text || root.arrow ? 12 : Math.round((parent.width - width) / 2)
        anchors.verticalCenter: parent.verticalCenter
        size: root.iconSize
        name: root.iconName
        color: root.enabled ? root.ink : root.ui.off
    }

    Words {
        id: label

        x: root.iconName ? 34 : 12
        anchors.verticalCenter: parent.verticalCenter
        ui: root.ui
        size: 14
        text: root.text
        color: root.enabled ? root.ui.text : root.ui.off
    }

    Icon {
        visible: root.arrow
        x: parent.width - 20
        anchors.verticalCenter: parent.verticalCenter
        size: 9
        name: root.arrow ? "chevron-down" : ""
        color: root.enabled ? root.ui.dim : root.ui.off
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }

    Loader {
        active: root.hint !== "" && mouse.containsMouse
        y: root.height + 6
        sourceComponent: Hint {
            ui: root.ui
            text: root.hint
            shown: true
        }
    }
}
