// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Several of a few things, inside an Expander: one stays at least. choices: [{ text, value }], values: the chosen ones
Item {
    id: root

    property var page: null
    property string title: ""
    property string sub: ""
    property var choices: []
    property var values: []
    readonly property bool all: root.choices.every(c => root.values.includes(c.value))

    signal picked(values: var)

    width: parent?.width ?? 0
    height: boxes.y + boxes.height + 14

    component Tick: Rectangle {
        id: tick

        property string text: ""
        property bool on: false

        signal clicked

        width: words.x + words.implicitWidth + 12
        height: 32
        radius: 4
        color: (area.pressed ? root.page?.kit?.cardPressed : area.containsMouse ? root.page?.kit?.cardHover : root.page?.kit?.inputBg) ?? "#2d2d2d"
        border.width: 1
        border.color: (tick.on || tick.activeFocus ? root.page?.kit?.accent : root.page?.kit?.inputBorder) ?? "#3d3d3d"
        activeFocusOnTab: true
        Accessible.role: Accessible.CheckBox
        Accessible.name: tick.text
        Accessible.checked: tick.on
        Keys.onSpacePressed: tick.clicked()
        Keys.onReturnPressed: event => event.isAutoRepeat || tick.clicked()
        Keys.onEnterPressed: event => event.isAutoRepeat || tick.clicked()

        Rectangle {
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            radius: 3
            color: tick.on ? (root.page?.kit?.accent ?? "#4cc2ff") : "transparent"
            border.width: tick.on ? 0 : 1
            border.color: root.page?.kit?.switchOffBorder ?? "#9e9e9e"

            SettingsIcon {
                anchors.centerIn: parent
                visible: tick.on
                size: 10
                name: "check"
                color: root.page?.kit?.accentFg ?? "#000000"
            }
        }
        Label {
            id: words

            x: 34
            anchors.verticalCenter: parent.verticalCenter
            page: root.page
            text: tick.text
        }
        Tap {
            id: area

            activeFocusOnTab: false // What is around it has the keyboard

            anchors.fill: parent
            hoverEnabled: true
            onClicked: tick.clicked()
        }
    }

    Rectangle {
        width: parent.width
        height: 1
        color: root.page?.kit?.dividerColor ?? "#323232"
    }
    Column {
        id: head

        x: 58
        y: 13
        width: parent.width - 74

        Label {
            page: root.page
            width: parent.width
            text: root.title
        }
        Label {
            page: root.page
            width: parent.width
            visible: text !== ""
            text: root.sub
            soft: true
            font.pixelSize: 12
        }
    }
    Flow {
        id: boxes

        x: 58
        y: head.y + head.height + 10
        width: parent.width - 74
        spacing: 8

        Tick {
            text: root.page?.tr("All") ?? ""
            on: root.all
            onClicked: root.picked(root.all ? [root.choices[0].value] : root.choices.map(c => c.value))
        }
        Repeater {
            model: root.choices

            Tick {
                id: one

                required property var modelData

                text: one.modelData.text
                on: root.values.includes(one.modelData.value)
                onClicked: {
                    const next = root.choices.map(c => c.value).filter(v => root.values.includes(v) !== (v === one.modelData.value));
                    if (next.length > 0)
                        root.picked(next);
                }
            }
        }
    }
}
