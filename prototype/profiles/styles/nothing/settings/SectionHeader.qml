// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})
    property string text: ""

    readonly property color sectionColor: root.kit?.sectionColor ?? "#8c8c8c"
    readonly property color fgColor: root.kit?.fg ?? "#f2f2f2"
    readonly property string dotFont: root.kit?.dotFont ?? "Doto"
    readonly property string headingText: root.control ? String(root.control.text ?? "") : root.text

    implicitWidth: row.implicitWidth
    implicitHeight: Math.max(24, row.implicitHeight + 8)

    RowLayout {
        id: row

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        spacing: 8

        Rectangle {
            implicitWidth: 4
            implicitHeight: 4
            radius: 2
            color: root.sectionColor
            Layout.alignment: Qt.AlignVCenter
        }

        Text {
            Layout.fillWidth: true
            text: root.headingText
            textFormat: Text.PlainText
            color: root.fgColor
            font {
                family: root.dotFont
                pixelSize: 15
                weight: Font.Black
                capitalization: Font.AllUppercase
                letterSpacing: 1.2
                variableAxes: ({ "ROND": 100, "wght": 900 })
            }
            elide: Text.ElideRight
        }
    }
}
