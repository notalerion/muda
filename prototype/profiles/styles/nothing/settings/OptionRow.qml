// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})
    property var strings: ({})

    readonly property color hoverColor: root.kit?.cardHover ?? "#1a1a1a"
    readonly property color pressedColor: root.kit?.cardPressed ?? "#222222"
    readonly property color cardBorder: root.kit?.cardBorderColor ?? "#262626"
    readonly property color fgColor: root.kit?.fg ?? "#f2f2f2"
    readonly property color subfgColor: root.kit?.subfg ?? "#8c8c8c"
    readonly property color accentColor: root.kit?.accent ?? "#d71921"
    readonly property color offBorder: root.kit?.switchOffBorder ?? "#5c5c5c"
    readonly property string fontFamily: root.kit?.fontFamily ?? "Space Grotesk"
    readonly property string monoFont: root.kit?.monoFont ?? "Space Mono"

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
    radius: 10

    implicitWidth: 320
    implicitHeight: 48

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        spacing: 12

        // Monochrome radio ring with signature red active center LED dot
        Rectangle {
            implicitWidth: 18
            implicitHeight: 18
            radius: 9
            color: "transparent"
            border.width: 1.5
            border.color: root.isActive ? root.fgColor : root.offBorder

            Rectangle {
                visible: root.isActive
                anchors.centerIn: parent
                width: 8
                height: 8
                radius: 4
                color: root.accentColor
            }
        }

        SettingsIcon {
            visible: root.iconKey !== ""
            name: root.iconKey
            size: 16
            color: root.fgColor
            accentColor: root.accentColor
        }

        Text {
            Layout.fillWidth: true
            text: root.labelText
            textFormat: Text.PlainText
            color: root.fgColor
            font.family: root.fontFamily
            font.pixelSize: 14
            font.weight: root.isActive ? Font.Medium : Font.Normal
            elide: Text.ElideRight
        }

        Rectangle {
            visible: root.isActive && badgeText.text !== ""
            implicitWidth: badgeText.implicitWidth + 14
            implicitHeight: 22
            radius: 11
            color: "transparent"
            border.width: 1
            border.color: root.cardBorder

            Text {
                id: badgeText

                anchors.centerIn: parent
                text: String(root.strings?.defaultLabel ?? "")
                textFormat: Text.PlainText
                color: root.subfgColor
                font {
                    family: root.monoFont
                    pixelSize: 10
                    letterSpacing: 1.0
                    capitalization: Font.AllUppercase
                }
            }
        }
    }

    MouseArea {
        id: rowMouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root.control && typeof root.control.activate === "function")
                root.control.activate();
        }
    }
}
