// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// A card for one app: its picture, name, a second line; at the right a text and what is put in it
Rectangle {
    id: root

    property var page: null
    property string picture: ""
    // A card without a picture
    property bool bare: false
    property string title: ""
    property string sub: ""
    property string value: ""
    property bool arrow: false
    property int edge: 16
    // Pressing the card does something
    property bool leads: root.arrow
    default property alias extra: side.data

    signal opened

    width: root.page?.width ?? 0
    height: 68
    radius: root.page?.kit?.cardRadius ?? 4
    color: (!root.leads || !area.containsMouse ? root.page?.kit?.cardColor : area.pressed ? root.page?.kit?.cardPressed : root.page?.kit?.cardHover) ?? "#2b2b2b"
    border.width: 1
    border.color: root.page?.kit?.cardBorderColor ?? "#353535"

    Tap {
        id: area

        anchors.fill: parent
        enabled: root.leads
        onClicked: root.opened()
    }

    Image {
        x: 16
        anchors.verticalCenter: parent.verticalCenter
        width: 32
        height: 32
        sourceSize.width: 64
        sourceSize.height: 64
        source: root.picture
        asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
        fillMode: Image.PreserveAspectFit
    }

    Column {
        x: root.bare ? 16 : 64
        anchors.verticalCenter: parent.verticalCenter
        width: ending.x - x - 16
        spacing: 2

        Label {
            page: root.page
            width: parent.width
            text: root.title
            textFormat: Text.PlainText
        }

        Label {
            page: root.page
            width: parent.width
            visible: text !== ""
            text: root.sub
            textFormat: Text.PlainText
            soft: true
            font.pixelSize: 12
        }
    }

    Row {
        id: ending

        anchors.right: parent.right
        anchors.rightMargin: root.edge
        anchors.verticalCenter: parent.verticalCenter
        spacing: 16

        Label {
            anchors.verticalCenter: parent.verticalCenter
            page: root.page
            visible: text !== ""
            text: root.value
            soft: true
        }

        Row {
            id: side

            anchors.verticalCenter: parent.verticalCenter
            visible: children.length > 0
            spacing: 8
        }

        SettingsIcon {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.arrow
            name: root.arrow ? "chevron_right" : ""
            size: 12
            color: root.page?.kit?.subfg ?? "#c5c5c5"
        }
    }
}
