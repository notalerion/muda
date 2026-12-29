// SPDX-License-Identifier: GPL-3.0-or-later
// Colours to click and a field for any other (RRGGBB). Every style gives it its corners, colours and font.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick

Row {
    id: root

    property var colors: []
    property string value: ""
    property real size: 24
    property real radius: root.size / 2
    property color ink: "white"
    property color line: "#40808080"
    property color field: "transparent"
    property real fieldRadius: 6
    property alias font: input.font

    signal picked(color: string)

    function plain(color: string): string {
        return color.length === 9 ? "#" + color.slice(3).toLowerCase() : color.toLowerCase();
    }

    spacing: 8

    Repeater {
        model: root.colors

        Rectangle {
            id: swatch

            required property string modelData
            readonly property bool on: root.plain(swatch.modelData) === root.plain(root.value)

            anchors.verticalCenter: parent?.verticalCenter
            width: root.size
            height: root.size
            radius: root.radius
            color: "transparent"
            border.width: swatch.on || area.containsMouse ? 2 : 0
            border.color: swatch.on ? root.ink : root.line

            Rectangle {
                anchors.fill: parent
                anchors.margins: swatch.on ? 4 : 1
                radius: Math.max(0, root.radius - anchors.margins)
                color: swatch.modelData
                border.width: 1
                border.color: root.line
            }

            MouseArea {
                id: area

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.picked(swatch.modelData)
            }
        }
    }

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: 84
        height: root.size + 6
        radius: root.fieldRadius
        color: root.field
        border.width: 1
        border.color: input.activeFocus ? root.ink : root.line

        TextInput {
            id: input

            anchors.fill: parent
            horizontalAlignment: TextInput.AlignHCenter
            verticalAlignment: TextInput.AlignVCenter
            activeFocusOnTab: true
            selectByMouse: true
            color: root.ink
            text: root.plain(root.value).replace("#", "")
            validator: RegularExpressionValidator {
                regularExpression: /#?[0-9A-Fa-f]{6}/
            }
            onAccepted: {
                root.picked("#" + input.text.replace("#", "").toLowerCase());
                input.text = Qt.binding(() => root.plain(root.value).replace("#", ""));
            }
        }
    }
}
