// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import ".."
import "../.." as Style

// Top of Home and System: this computer at the left, network and updates at the right
Item {
    id: root

    required property var page

    readonly property var net: root.page.services?.network ?? null
    readonly property string wall: root.page.services?.wallpaper?.currentStill ?? ""
    property bool editing: false

    width: root.page.width
    height: (root.page.narrow ? infos.y + infos.height : 57) + 22

    Rectangle {
        id: picture

        width: 120
        height: 57
        radius: 4
        color: "#000000"

        Image {
            anchors.fill: parent
            anchors.margins: 3
            source: root.wall === "" ? "" : (root.wall.startsWith("file:") ? root.wall : "file://" + root.wall)
            sourceSize.width: 240
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
    }

    Column {
        anchors.left: picture.right
        anchors.leftMargin: 16
        anchors.right: root.page.narrow ? parent.right : infos.left
        anchors.rightMargin: 16
        visible: !root.editing

        Label {
            page: root.page
            width: parent.width
            text: root.page.sys?.hostName ?? ""
            font.pixelSize: 18
            font.weight: Font.DemiBold
        }

        Label {
            page: root.page
            width: parent.width
            text: root.page.sys?.device || root.page.sys?.osName || ""
            font.pixelSize: Style.Looks.text(13)
        }

        Link {
            page: root.page
            text: root.page.tr("Rename this PC")
            onClicked: {
                field.text = root.page.sys.hostName;
                root.editing = true;
                field.forceActiveFocus();
                field.selectAll();
            }
        }
    }

    Row {
        anchors.left: picture.right
        anchors.leftMargin: 16
        anchors.verticalCenter: picture.verticalCenter
        spacing: 8
        visible: root.editing

        Rectangle {
            width: 190
            height: 32
            radius: 4
            color: root.page.kit.inputBg
            border.width: 1
            border.color: field.text === "" || root.page.sys?.isHostName(field.text) ? root.page.kit.accent : "#c42b1c"

            TextInput {
                id: field

                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                maximumLength: 63
                color: root.page.kit.fg
                selectionColor: root.page.kit.accent
                font.family: root.page.kit.fontFamily
                font.pixelSize: Style.Looks.text(14)
                onAccepted: save.clicked()
                Keys.onEscapePressed: root.editing = false

                HoverHandler {
                    cursorShape: Qt.IBeamCursor
                }
            }
        }

        PushButton {
            id: save

            page: root.page
            primary: true
            text: root.page.tr("Save")
            enabled: Boolean(root.page.sys?.isHostName(field.text))
            onClicked: {
                if (!enabled)
                    return;
                if (field.text !== root.page.sys.hostName)
                    root.page.sys.rename(field.text);
                root.editing = false;
            }
        }

        PushButton {
            page: root.page
            text: root.page.tr("Cancel")
            onClicked: root.editing = false
        }
    }

    Row {
        id: infos

        x: root.page.narrow ? 0 : root.width - width
        y: root.page.narrow ? 73 : 10
        spacing: 28

        Status {
            icon: "network"
            picture: root.net?.link === "ethernet" ? root.page.devicePicture("ethernet", "") : ""
            off: !root.net?.connected
            title: root.net?.connected ? (root.net.type === "ethernet" ? root.page.tr("Ethernet") : root.net.ssid || root.page.tr("Wi-Fi")) : root.page.tr("Not connected")
            sub: root.net?.online ? root.page.tr("Connected") : root.page.tr("No internet")
            onOpened: root.page.go(1003, -1)
        }

        Status {
            icon: "update"
            title: root.page.tr("Windows Update")
            sub: root.page.services?.updates?.lookedText || (root.page.services?.updates?.headline ?? "")
            onOpened: root.page.go(1011, -1)
        }
    }

    component Status: Item {
        id: status

        property string icon
        property string picture
        property bool off: false
        property string title
        property string sub

        signal opened

        width: 36 + words.width
        height: 40

        NavIcon {
            anchors.verticalCenter: parent.verticalCenter
            page: root.page
            name: status.icon
            size: 22
            visible: !status.off && status.picture === ""
        }

        Image {
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            height: 22
            sourceSize.width: 44
            sourceSize.height: 44
            fillMode: Image.PreserveAspectFit
            source: status.picture
            visible: !status.off && status.picture !== ""
        }

        // Windows shows a plain globe without a connection
        SettingsIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: root.page.kit.icon("globe") ?? ""
            size: 22
            color: root.page.kit.fg
            visible: status.off
        }

        Column {
            id: words

            x: 36
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(190, Math.max(first.implicitWidth, second.implicitWidth))

            Label {
                id: first

                page: root.page
                width: parent.width
                text: status.title
                font.weight: Font.DemiBold
            }

            Label {
                id: second

                page: root.page
                width: parent.width
                visible: text !== ""
                text: status.sub
                soft: true
                font.pixelSize: Style.Looks.text(12)
            }
        }

        TapArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: status.opened()
        }
    }
}
