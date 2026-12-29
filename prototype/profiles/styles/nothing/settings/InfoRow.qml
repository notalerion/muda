// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})

    readonly property color fgColor: root.kit?.fg ?? "#f2f2f2"
    readonly property color subfgColor: root.kit?.subfg ?? "#8c8c8c"
    readonly property color accentColor: root.kit?.accent ?? "#d71921"
    readonly property string fontFamily: root.kit?.fontFamily ?? "Space Grotesk"
    readonly property string monoFont: root.kit?.monoFont ?? "Space Mono"

    readonly property string labelText: String(root.control?.label ?? "")
    readonly property string subText: String(root.control?.subtext ?? "")
    readonly property string valueText: String(root.control?.value ?? "")
    readonly property bool hasCustomLeading: Boolean(root.control?.hasCustomLeading ?? false)
    readonly property string iconKey: {
        const raw = String(root.control?.icon ?? "");
        if (raw === "")
            return "";
        if (root.kit && typeof root.kit.icon === "function")
            return String(root.kit.icon(raw));
        return raw;
    }

    implicitWidth: 360
    implicitHeight: Math.max(54, contentRow.implicitHeight + 24)

    RowLayout {
        id: contentRow

        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 14

        Loader {
            visible: root.hasCustomLeading
            active: root.hasCustomLeading
            sourceComponent: root.control?.leadingComponent ?? null
            Layout.alignment: Qt.AlignVCenter
        }

        SettingsIcon {
            visible: !root.hasCustomLeading && root.iconKey !== ""
            name: root.iconKey
            size: 16
            color: root.fgColor
            accentColor: root.accentColor
            Layout.alignment: Qt.AlignVCenter
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: root.labelText
                textFormat: Text.PlainText
                color: root.fgColor
                font.family: root.fontFamily
                font.pixelSize: 14
                font.weight: Font.Medium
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

        Text {
            Layout.maximumWidth: Math.round(root.width * 0.48)
            horizontalAlignment: Text.AlignRight
            text: root.valueText
            visible: text !== ""
            textFormat: Text.PlainText
            color: root.subfgColor
            font {
                family: root.monoFont
                pixelSize: 12
            }
            elide: Text.ElideRight
        }
    }
}
