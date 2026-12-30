// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Prefs.qml, component Act (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../.."

Item {
    id: root

    property var kit: null
    property string icon: ""
    property Component leading: null
    property string title: ""
    property string sub: ""
    property string value: ""
    property bool bad: false
    property bool lit: false
    property bool clickable: false
    property var actions: []

    readonly property bool pictured: root.leading !== null || root.icon !== ""

    signal clicked

    width: parent?.width ?? 0
    implicitWidth: 360
    implicitHeight: Math.max(64, words.height + 20)
    height: implicitHeight

    Rectangle {
        anchors.fill: parent
        anchors.bottomMargin: 6
        visible: root.clickable
        radius: Math.min(29, height / 2)
        color: (area.pressed ? root.kit?.trackBg : area.containsMouse ? root.kit?.tile : "transparent") ?? "transparent"

        Tap {
            id: area

            anchors.fill: parent
            enabled: root.clickable
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clicked()
        }
    }
    Rectangle {
        id: circle

        visible: root.pictured
        anchors.verticalCenter: words.verticalCenter
        x: root.clickable ? 4 : 0
        width: 50
        height: 50
        radius: 25
        color: root.leading ? "transparent" : (root.lit ? root.kit?.fg : root.kit?.tile) ?? "#1a1a1a"

        Loader {
            anchors.centerIn: parent
            active: root.leading !== null
            sourceComponent: root.leading
        }
        SettingsIcon {
            visible: root.leading === null
            anchors.centerIn: parent
            size: 20
            name: root.icon
            color: (root.lit ? root.kit?.ink : root.kit?.fg) ?? "#f2f2f2"
            accentColor: root.kit?.accent ?? "#d71921"
        }
    }
    Column {
        id: words

        x: root.pictured ? 70 : root.clickable ? 22 : 0
        y: (parent.height - 6 - height) / 2
        width: ending.x - x - 18
        spacing: 3

        Text {
            width: parent.width
            text: root.title
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: root.kit?.fg ?? "#f2f2f2"
            font.family: root.kit?.fontFamily ?? "Space Grotesk"
            font.pixelSize: 16
        }
        Text {
            width: parent.width
            visible: text !== ""
            text: root.sub
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: (root.bad ? root.kit?.danger : root.kit?.subfg) ?? "#8c8c8c"
            font.family: root.kit?.fontFamily ?? "Space Grotesk"
            font.pixelSize: 13
        }
    }
    Row {
        id: ending

        anchors.right: parent.right
        anchors.rightMargin: root.clickable ? 18 : 0
        anchors.verticalCenter: words.verticalCenter
        spacing: 8

        GlyphLabel {
            anchors.verticalCenter: parent.verticalCenter
            visible: text !== ""
            width: Math.min(implicitWidth, root.width * 0.48)
            text: root.value
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignRight
            rightPadding: root.actions.length > 0 ? 8 : 0
            color: root.kit?.subfg ?? "#8c8c8c"
        }
        Repeater {
            model: root.actions

            Pill {
                required property var modelData

                kit: root.kit
                text: modelData.text
                enabled: !modelData.off
                bad: Boolean(modelData.bad)
                onClicked: modelData.run()
            }
        }
    }
}
