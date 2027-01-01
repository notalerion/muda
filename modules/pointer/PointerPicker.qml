// SPDX-License-Identifier: GPL-3.0-or-later
// The mouse pointer of the style that is worn: shape and size. The Settings of every style load this one and give it their colours
pragma ComponentBehavior: Bound

import QtQuick

Column {
    id: root

    property var access: null // services/access.qml
    property var tr: text => text
    property color fg: "#ffffff"
    property color sub: "#c0c0c0"
    property color tile: "#2b2b2b"
    property color line: "#3a3a3a"
    property color accent: "#4cc2ff"
    property string face: ""
    property real radius: 4

    spacing: 8
    topPadding: 6
    bottomPadding: 6

    component Words: Text {
        textFormat: Text.PlainText
        color: root.fg
        font.family: root.face
        font.pixelSize: 13
        elide: Text.ElideRight
    }

    component Cell: Rectangle {
        id: cell

        property bool on: false
        property string name: ""

        signal picked()

        radius: root.radius
        color: hand.containsMouse ? Qt.alpha(root.fg, 0.08) : root.tile
        border.width: cell.on || cell.activeFocus ? 2 : 1
        border.color: cell.activeFocus ? root.fg : cell.on ? root.accent : root.line
        activeFocusOnTab: true
        Accessible.role: Accessible.RadioButton
        Accessible.name: cell.name
        Accessible.checked: cell.on
        Keys.onReturnPressed: cell.picked()
        Keys.onSpacePressed: cell.picked()

        MouseArea {
            id: hand

            anchors.fill: parent
            hoverEnabled: true
            onPressed: {
                // The mouse leaves no ring behind
                const at = Window.activeFocusItem;
                if (at && !(at instanceof TextInput))
                    at.focus = false;
            }
            onClicked: cell.picked()
        }
    }

    Grid {
        id: grid

        columns: Math.max(2, Math.floor((root.width + 8) / 200))
        spacing: 8

        Repeater {
            model: root.access?.pointers ?? []

            delegate: Cell {
                id: one

                required property var modelData

                width: Math.floor((root.width - (grid.columns - 1) * 8) / grid.columns)
                height: 92
                name: root.tr(one.modelData.name)
                on: one.modelData.id === root.access.pointerTheme
                onPicked: root.access.setPointer(one.modelData.id, root.access.pointerSize)

                // White and black ones are both seen on this
                Rectangle {
                    x: 6
                    y: 6
                    width: parent.width - 12
                    height: 52
                    radius: Math.max(0, root.radius - 2)
                    color: "#7b8794"

                    Image {
                        anchors.centerIn: parent
                        width: Math.min(sourceSize.width, parent.width - 8)
                        height: 48
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        source: one.modelData.picture ? `file://${one.modelData.picture}` : ""
                    }
                }
                Words {
                    x: 10
                    y: 66
                    width: parent.width - 20
                    text: one.on && root.access.pointerBusy ? root.tr("One moment…") : one.modelData.here ? one.name : `${one.name} · ${root.tr("download")}`
                }
            }
        }
    }

    Row {
        spacing: 8

        Words {
            height: 32
            rightPadding: 6
            verticalAlignment: Text.AlignVCenter
            text: root.tr("Size")
        }
        Repeater {
            model: [24, 28, 32, 40, 48, 64, 96]

            delegate: Cell {
                id: size

                required property int modelData

                width: 44
                height: 32
                name: `${root.tr("Size")} ${size.modelData}`
                on: size.modelData === root.access?.pointerSize
                onPicked: root.access.setPointer(root.access.pointerTheme, size.modelData)

                Words {
                    anchors.centerIn: parent
                    text: size.modelData
                }
            }
        }
        Cell {
            visible: Boolean(root.access?.pointerChanged)
            width: again.implicitWidth + 24
            height: 32
            name: again.text
            onPicked: root.access.setPointer("", root.access.pointerSize)

            Words {
                id: again

                anchors.centerIn: parent
                text: root.tr("As the style has it")
            }
        }
    }

    Words {
        width: root.width
        wrapMode: Text.Wrap
        color: root.sub
        font.pixelSize: 12
        text: root.tr("Each style keeps its own. Programs that are open may show it when they start again.")
    }
}
