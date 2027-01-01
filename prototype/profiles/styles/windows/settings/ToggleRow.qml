// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import QtQuick.Layouts
import ".." as Style
import "pages"

FluentRow {
    id: root

    property var strings: ({})
    property bool interactive: false
    property string iconName: ""

    readonly property bool ticks: Boolean(root.control?.ticks)
    readonly property bool isChecked: Boolean(root.control?.checked ?? false)

    heading: String(root.control?.text ?? "")
    sign: root.iconName || root.signOf(root.control?.icon?.name)
    off: root.control ? !root.control.enabled : false
    hovered: root.interactive ? rowMouse.containsMouse : Boolean(root.control?.hovered ?? false)
    place: [
        Text {
            text: root.isChecked ? String(root.strings?.on ?? "") : String(root.strings?.off ?? "")
            visible: text !== "" && !root.ticks
            color: root.fgColor
            font.family: root.fontFamily
            font.pixelSize: Style.Looks.text(14)
            Layout.rightMargin: -8
            Layout.alignment: Qt.AlignVCenter
        },
        // Fluent 2 pill switch (40x20)
        Rectangle {
            id: pill

            visible: !root.ticks
            implicitWidth: 40
            implicitHeight: 20
            radius: 10
            Layout.alignment: Qt.AlignVCenter
            color: root.isChecked ? root.kit.accent : root.kit.switchOffBg
            border.width: root.isChecked ? 0 : 1
            border.color: root.kit.switchOffBorder

            Behavior on color {
                ColorAnimation {
                    duration: Style.Motion.fading(110)
                }
            }

            Rectangle {
                width: 12
                height: 12
                radius: 6
                anchors.verticalCenter: parent.verticalCenter
                x: root.isChecked ? (pill.width - width - 4) : 4
                color: root.isChecked ? root.kit.accentFg : root.kit.switchOffKnob

                Behavior on x {
                    NumberAnimation {
                        duration: Style.Motion.time(110)
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    ]

    Binding {
        target: root
        property: "leading"
        when: root.ticks
        value: box
    }

    Component {
        id: box

        Rectangle {
            implicitWidth: 20
            implicitHeight: 20
            radius: 4
            color: root.isChecked ? root.kit.accent : "transparent"
            border.width: root.isChecked ? 0 : 1
            border.color: root.kit.switchOffBorder

            SettingsIcon {
                anchors.centerIn: parent
                visible: root.isChecked
                size: 12
                name: "check"
                color: root.kit.accentFg
            }
        }
    }

    // Inside a row of the shell, which has the keyboard itself
    Rectangle {
        anchors.fill: parent
        visible: root.control?.visualFocus ?? false
        color: "transparent"
        radius: root.radius
        border.width: root.kit.ringWidth
        border.color: root.fgColor
    }

    TapArea {
        id: rowMouse

        anchors.fill: parent
        visible: root.interactive
        enabled: root.interactive && !root.off
        onClicked: {
            if (!root.control)
                return;
            root.control.checked = !root.isChecked;
            if (typeof root.control.toggled === "function")
                root.control.toggled();
        }
    }
}
