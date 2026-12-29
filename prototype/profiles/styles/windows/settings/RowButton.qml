// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})
    property bool drawCard: false

    readonly property color cardBg: root.kit?.cardColor ?? "#2b2b2b"
    readonly property color cardHover: root.kit?.cardHover ?? "#323232"
    readonly property color rowHover: root.kit?.rowHover ?? "#08ffffff"
    readonly property color cardPressed: root.kit?.cardPressed ?? "#262626"
    readonly property color cardBorder: root.kit?.cardBorderColor ?? "#353535"
    readonly property color fgColor: root.kit?.fg ?? "#ffffff"
    readonly property color subfgColor: root.kit?.subfg ?? "#c8c8c8"
    readonly property string fontFamily: root.kit?.fontFamily ?? "Noto Sans"

    readonly property bool isDisabled: Boolean(root.control?.disabled ?? false)
    readonly property string titleText: String(root.control?.text ?? "")
    readonly property string subText: String(root.control?.subtext ?? "")
    readonly property string iconKey: {
        const raw = String(root.control?.icon ?? "");
        if (raw === "")
            return "";
        if (root.kit && typeof root.kit.icon === "function")
            return String(root.kit.icon(raw));
        return raw;
    }
    readonly property string trailingKey: {
        const raw = String(root.control?.trailingIcon ?? "");
        if (raw === "")
            return "";
        if (root.kit && typeof root.kit.icon === "function")
            return String(root.kit.icon(raw));
        return raw;
    }

    color: {
        if (btnMouse.pressed && !root.isDisabled)
            return root.cardPressed;
        if (btnMouse.containsMouse && !root.isDisabled)
            return root.drawCard ? root.cardHover : root.rowHover;
        return root.drawCard ? root.cardBg : "transparent";
    }
    radius: root.kit?.cardRadius ?? 4
    border.width: root.drawCard ? (root.kit?.cardBorderWidth ?? 1) : 0
    border.color: root.drawCard ? root.cardBorder : "transparent"

    implicitWidth: 360
    implicitHeight: Math.max(68, contentRow.implicitHeight + 24)

    RowLayout {
        id: contentRow

        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 20
        opacity: root.isDisabled ? 0.45 : 1.0

        SettingsIcon {
            visible: root.iconKey !== ""
            name: root.iconKey
            size: 20
            Layout.leftMargin: 2
            color: root.fgColor
            Layout.alignment: Qt.AlignVCenter
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: root.titleText
                textFormat: Text.PlainText
                color: root.fgColor
                font.family: root.fontFamily
                font.pixelSize: 14
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                visible: root.subText !== ""
                text: root.subText
                textFormat: Text.PlainText
                color: root.subfgColor
                font.family: root.fontFamily
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }

        SettingsIcon {
            visible: root.trailingKey !== ""
            name: root.trailingKey
            size: 12
            Layout.rightMargin: 2
            color: root.subfgColor
            Layout.alignment: Qt.AlignVCenter
        }
    }

    MouseArea {
        id: btnMouse

        anchors.fill: parent
        enabled: !root.isDisabled
        hoverEnabled: true
        onClicked: mouse => {
            if (root.control && typeof root.control.clicked === "function")
                root.control.clicked(mouse);
        }
    }
}
