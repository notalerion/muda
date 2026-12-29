// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// A device of this computer: picture, name, state, battery; open it for everything else
Rectangle {
    id: root

    property var page: null
    property var item: null
    property bool open: false
    property bool renaming: false
    readonly property var bt: root.page?.services?.bluetooth ?? null
    readonly property string deviceId: String(root.item?.id ?? "")
    readonly property bool connected: Boolean(root.item?.connected)
    readonly property int battery: Math.round(Number(root.item?.battery ?? -1) * 100)

    signal openRequested(on: bool)

    onOpenChanged: root.renaming = false

    width: root.page?.width ?? 0
    height: 68 + (root.open ? body.height + 16 : 0)
    radius: root.page?.kit?.cardRadius ?? 4
    color: root.page?.kit?.cardColor ?? "#2b2b2b"
    border.width: 1
    border.color: root.page?.kit?.cardBorderColor ?? "#353535"

    Rectangle {
        width: parent.width
        height: 68
        radius: root.radius
        color: area.containsMouse ? (root.page?.kit?.rowHover ?? "#08ffffff") : "transparent"
    }
    DeviceMark {
        x: 14
        y: 18
        page: root.page
        kind: String(root.item?.icon ?? "")
        name: String(root.item?.name ?? "")
    }
    Column {
        x: 62
        y: 34 - height / 2
        width: ending.x - x - 12
        spacing: 2

        Label {
            page: root.page
            width: parent.width
            text: root.item?.name || root.page?.tr("Unknown device")
            textFormat: Text.PlainText
        }
        Row {
            spacing: 6

            Rectangle {
                visible: root.connected
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                radius: 3
                color: root.page?.kit?.dark ? "#6ccb5f" : "#0f7b0f" // WinUI SystemFillColorSuccess
            }
            Label {
                page: root.page
                soft: true
                font.pixelSize: 12
                text: root.item?.disconnecting ? root.page.tr("Disconnecting...") : root.item?.connecting ? root.page.tr("Connecting...") : root.connected ? root.page.tr("Connected") : root.page?.tr("Not connected") ?? ""
            }
        }
    }
    Row {
        id: ending

        anchors.right: parent.right
        anchors.rightMargin: 18
        y: 34 - height / 2
        spacing: 10

        Label {
            page: root.page
            anchors.verticalCenter: parent.verticalCenter
            visible: root.battery >= 0
            soft: true
            text: `${root.battery}%`
        }
        SettingsIcon {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.battery >= 0 && root.connected
            size: 20
            name: "battery"
            color: root.page?.kit?.subfg ?? "#c5c5c5"
        }
        SettingsIcon {
            anchors.verticalCenter: parent.verticalCenter
            size: 12
            name: root.open ? "chevron_up" : "chevron_down"
            color: root.page?.kit?.subfg ?? "#c5c5c5"
        }
    }
    MouseArea {
        id: area

        width: parent.width
        height: 68
        hoverEnabled: true
        onClicked: root.openRequested(!root.open)
    }

    Column {
        id: body

        x: 62
        y: 68
        width: parent.width - x - 16
        visible: root.open
        spacing: 12

        ErrorLabel {
            page: root.page
            width: parent.width
            text: root.bt?.errorId === root.deviceId ? root.bt.error : ""
        }
        Field {
            id: field

            page: root.page
            visible: root.renaming
            input.maximumLength: 60
            onAccepted: rename.clicked()
        }
        Row {
            spacing: 8

            PushButton {
                page: root.page
                visible: !root.renaming
                primary: !root.connected
                enabled: !root.item?.connecting && Boolean(root.bt?.enabled)
                text: root.connected ? root.page.tr("Disconnect") : root.page?.tr("Connect") ?? ""
                onClicked: {
                    if (enabled)
                        root.bt.toggleDevice(root.deviceId);
                }
            }
            PushButton {
                id: rename

                page: root.page
                primary: root.renaming
                text: root.renaming ? root.page.tr("Save") : root.page?.tr("Rename") ?? ""
                onClicked: {
                    if (root.renaming && field.text.trim() !== "") {
                        root.bt.rename(root.deviceId, field.text);
                        root.renaming = false;
                    } else if (!root.renaming) {
                        field.text = root.item.name;
                        root.renaming = true;
                        field.input.forceActiveFocus();
                        field.input.selectAll();
                    }
                }
            }
            PushButton {
                page: root.page
                text: root.renaming ? root.page.tr("Cancel") : root.page?.tr("Remove device") ?? ""
                onClicked: {
                    if (root.renaming)
                        root.renaming = false;
                    else
                        root.bt.forget(root.deviceId);
                }
            }
        }
    }
}
