// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import qs.pieces
import QtQuick.Layouts
import "pages"
import ".." as Style

Rectangle {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})
    property var strings: ({})

    readonly property color hoverColor: root.kit.cardHover
    readonly property color pressedColor: root.kit.cardPressed
    readonly property color fgColor: root.kit.fg
    readonly property color subfgColor: root.kit.subfg
    readonly property color accentColor: root.kit.accent
    readonly property color accentFg: root.kit.accentFg
    readonly property color offBorder: root.kit.switchOffBorder
    readonly property string fontFamily: root.kit.fontFamily

    readonly property bool isActive: Boolean(root.control?.active ?? false)
    readonly property string picture: String(root.control?.picture ?? "")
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

        Image {
            visible: root.picture !== ""
            source: root.picture
            sourceSize: Qt.size(64, 64)
            fillMode: Image.PreserveAspectFit
            Layout.preferredWidth: 32
            Layout.preferredHeight: 32
        }

        SettingsIcon {
            visible: root.picture === "" && root.iconKey !== ""
            name: root.iconKey
            size: 16
            color: root.fgColor
        }

        Text {
            Layout.fillWidth: true
            text: root.labelText
            color: root.fgColor
            font.family: root.fontFamily
            font.pixelSize: Style.Looks.text(14)
            elide: Text.ElideRight
        }

        Text {
            text: String(root.strings?.defaultLabel ?? "")
            visible: root.isActive && text !== ""
            color: root.subfgColor
            font.family: root.fontFamily
            font.pixelSize: Style.Looks.text(12)
        }
    }

    TapArea {
        id: rowMouse

        anchors.fill: parent
        onClicked: {
            if (root.control && typeof root.control.activate === "function")
                root.control.activate();
        }
    }
}
