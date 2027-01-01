// SPDX-License-Identifier: GPL-3.0-or-later
// From: GlyphWindowCard.qml and slots/altTab/nothing/AltTabCard.qml, which each had their own
// The line over the picture of a window: sign, title, whether it is minimised, and under the pointer the cross.
import QtQuick
import QtQuick.Layouts
import "glyph"

RowLayout {
    id: root

    required property string title
    required property string appId
    property string role: ""
    property int disc: 36
    property bool lit: false
    property bool minimized: false
    property bool closes: false
    property bool active: true
    readonly property bool overCross: cross.containsMouse

    signal closeRequested()

    Layout.fillWidth: true
    Layout.leftMargin: 4
    Layout.rightMargin: 4
    spacing: 8

    Rectangle {
        implicitWidth: root.disc
        implicitHeight: root.disc
        radius: root.disc / 2
        color: root.lit ? (Theme.light ? Theme.s1 : Theme.ink) : Theme.s3

        AppSign {
            anchors.centerIn: parent
            width: root.disc - 14
            height: root.disc - 14
            names: [root.appId]
            role: root.role
            active: root.active
        }
    }

    Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        elide: Text.ElideRight
        maximumLineCount: 1
        text: root.title
        color: root.lit ? Theme.ink : root.minimized ? Theme.grey : Theme.fg
        font {
            family: Theme.ui
            pixelSize: 15
            weight: Font.Medium
        }
    }

    Rectangle {
        visible: root.minimized && !root.closes
        radius: 8
        color: Theme.s1
        border {
            width: 1
            color: Theme.s3
        }
        implicitWidth: word.implicitWidth + 10
        implicitHeight: 18

        GlyphLabel {
            id: word

            anchors.centerIn: parent
            text: Theme.services?.i18n?.tr("min") ?? "min"
            px: 9
            color: Theme.grey
        }
    }

    Rectangle {
        visible: root.closes
        implicitWidth: 28
        implicitHeight: 28
        radius: 14
        color: cross.containsMouse ? Theme.red : root.lit ? "transparent" : Theme.s2

        Icon {
            anchors.centerIn: parent
            text: "\u{F0156}"
            font.pixelSize: 16
            color: cross.containsMouse ? Theme.on(Theme.red) : root.lit ? Theme.ink : Theme.fg
        }

        MouseArea {
            id: cross

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.closeRequested()
        }
    }
}
