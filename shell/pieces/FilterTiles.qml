// SPDX-License-Identifier: GPL-3.0-or-later
// The colour filters to choose from (services.access.colourFilter), each with the same colours as it shows them.
// Every style gives it its corners, colours and font. New: looked at LightSwatches.qml and PointerPicker.qml.
pragma ComponentBehavior: Bound

import QtQuick

Grid {
    id: root

    required property var filter
    property real radius: 6
    property color fg: "white"
    property color line: "#40808080"
    property color accent: "white"
    property color tile: "transparent"
    property string face: ""
    readonly property var sample: ["#d13438", "#f7630c", "#ffb900", "#498205", "#0078d4", "#8764b8"]
    readonly property real side: (root.width - root.spacing * (root.columns - 1)) / root.columns

    columns: root.width < 460 ? 2 : 3
    spacing: 8
    Component.onCompleted: root.filter.load()

    Repeater {
        model: root.filter.all

        Rectangle {
            id: choice

            required property var modelData
            readonly property bool worn: root.filter.kind === choice.modelData.id

            width: root.side
            height: words.y + words.height + 10
            radius: root.radius
            color: root.tile
            border.width: choice.worn ? 2 : 1
            border.color: choice.worn ? root.accent : area.containsMouse ? root.fg : root.line
            activeFocusOnTab: true

            Accessible.role: Accessible.RadioButton
            Accessible.name: choice.modelData.text
            Accessible.checked: choice.worn
            Accessible.onPressAction: root.filter.pick(choice.modelData.id)

            Keys.onPressed: event => {
                const back = event.key === Qt.Key_Left || event.key === Qt.Key_Up;
                if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key))
                    root.filter.pick(choice.modelData.id);
                else if (back || event.key === Qt.Key_Right || event.key === Qt.Key_Down)
                    choice.nextItemInFocusChain(!back)?.forceActiveFocus(Qt.TabFocusReason);
                else
                    return;
                event.accepted = true;
            }

            Row {
                id: colours

                x: 10
                y: 10

                Repeater {
                    model: root.sample

                    Rectangle {
                        required property string modelData

                        width: (choice.width - 20) / root.sample.length
                        height: 32
                        color: root.filter.through(modelData, choice.modelData)
                    }
                }
            }

            Text {
                id: words

                x: 10
                y: colours.y + 40
                width: choice.width - 20
                text: choice.modelData.text
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                color: root.fg
                font.family: root.face
                font.pixelSize: 13
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: -4
                visible: choice.activeFocus
                radius: root.radius + 4
                color: "transparent"
                border.width: 2
                border.color: root.fg
            }

            MouseArea {
                id: area

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.filter.pick(choice.modelData.id)
            }
        }
    }
}
