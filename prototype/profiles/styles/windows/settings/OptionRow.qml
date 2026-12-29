// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})
    property var strings: ({})

    readonly property color hoverColor: root.kit?.cardHover ?? "#323232"
    readonly property color pressedColor: root.kit?.cardPressed ?? "#262626"
    readonly property color fgColor: root.kit?.fg ?? "#ffffff"
    readonly property color subfgColor: root.kit?.subfg ?? "#c8c8c8"
    readonly property color accentColor: root.kit?.accent ?? "#4cc2ff"
    readonly property color accentFg: root.kit?.accentFg ?? "#000000"
    readonly property color offBorder: root.kit?.switchOffBorder ?? "#9e9e9e"
    readonly property string fontFamily: root.kit?.fontFamily ?? "Noto Sans"

    readonly property bool isActive: Boolean(root.control?.active ?? false)
    readonly property string labelText: String(root.control?.label ?? "")
    readonly property string iconKey: {
        const raw = String(root.control?.icon ?? "");
        if (raw === "")
            return "";
        if (root.kit && typeof root.kit.icon === "function")
            return String(root.kit.icon(raw));
        return raw;
    }

    color: rowMouse.pressed ? root.pressedColor : (rowMouse.containsMouse ? root.hoverColor : "transparent")
    radius: 4

    implicitWidth: 320
    implicitHeight: 48

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 12

        Rectangle {
            implicitWidth: 18
            implicitHeight: 18
            radius: 9
            color: root.isActive ? root.accentColor : "transparent"
            border.width: root.isActive ? 0 : 1.5
            border.color: root.offBorder

            Rectangle {
                visible: root.isActive
                anchors.centerIn: parent
                width: 7
                height: 7
                radius: 4
                color: root.accentFg
            }
        }

        SettingsIcon {
            visible: root.iconKey !== ""
            name: root.iconKey
            size: 16
            color: root.fgColor
        }

        Text {
            Layout.fillWidth: true
            text: root.labelText
            color: root.fgColor
            font.family: root.fontFamily
            font.pixelSize: 14
            elide: Text.ElideRight
        }

        Text {
            text: String(root.strings?.defaultLabel ?? "")
            visible: root.isActive && text !== ""
            color: root.subfgColor
            font.family: root.fontFamily
            font.pixelSize: 12
        }
    }

    MouseArea {
        id: rowMouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: {
            if (root.control && typeof root.control.activate === "function")
                root.control.activate();
        }
    }
}
