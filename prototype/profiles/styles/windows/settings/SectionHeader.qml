// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import ".." as Style

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})
    property string text: ""

    readonly property color sectionColor: root.kit.sectionColor
    readonly property string fontFamily: root.kit.fontFamily
    readonly property string headingText: root.control ? String(root.control.text ?? "") : root.text

    implicitWidth: heading.implicitWidth
    implicitHeight: heading.implicitHeight + 10

    Text {
        id: heading

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        text: root.headingText
        textFormat: Text.PlainText
        color: root.sectionColor
        font.family: root.fontFamily
        font.pixelSize: Style.Looks.text(14)
        font.weight: Font.DemiBold
        elide: Text.ElideRight
    }
}
