// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

// Where the backup goes, and its password
PageBase {
    id: root

    readonly property var care: SettingsKit.services?.care ?? null
    property string kind: "disk"
    property string disk: ""
    readonly property bool far: root.kind === "server" || root.kind === "share"
    readonly property bool complete: password.text.length >= 8 && password.text === twice.text && (root.kind === "disk" ? root.disk !== "" : root.kind === "folder" ? path.text.startsWith("/") : host.text !== "" && (root.kind !== "share" || share.text !== ""))

    title: Tr.tr("Place of the backup")
    isSubPage: true
    Component.onCompleted: root.care?.loadBackup()

    function send(): void {
        if (!root.complete || root.care.connecting)
            return;
        const disk = root.care.backup.disks.find(d => d.uuid === root.disk);
        root.care.connect({
            kind: root.kind,
            uuid: root.disk,
            name: disk?.name ?? "",
            path: root.far ? folder.text : path.text,
            user: user.text,
            host: host.text,
            share: share.text
        }, password.text, secret.text, () => {
            password.clear();
            twice.clear();
            secret.clear();
            root.care.start();
            root.nState.closeSubPage();
        });
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true
            title: Tr.tr("Where to")

            Repeater {
                model: root.care?.kinds ?? []

                RowButton {
                    required property var modelData

                    icon: modelData.icon
                    text: modelData.text
                    subtext: modelData.sub
                    trailingIcon: root.kind === modelData.value ? "check_circle" : ""
                    onClicked: root.kind = modelData.value
                }
            }
        }

        Group {
            title: root.care?.kinds.find(k => k.value === root.kind)?.text ?? ""

            InfoRow {
                visible: root.kind === "disk" && (root.care?.backup.disks ?? []).length === 0
                label: Tr.tr("No other disk is there")
                subtext: Tr.tr("Plug one in, then press Look again")
            }

            Repeater {
                model: root.kind === "disk" ? root.care?.backup.disks ?? [] : []

                RowButton {
                    required property var modelData

                    icon: modelData.removable ? "usb" : "hard_drive"
                    text: modelData.name
                    subtext: modelData.mount ? Tr.tr("%1 free of %2").arg(root.care.size(modelData.free)).arg(root.care.size(modelData.size)) : root.care.size(modelData.size)
                    trailingIcon: root.disk === modelData.uuid ? "check_circle" : ""
                    onClicked: root.disk = modelData.uuid
                }
            }

            RowButton {
                visible: root.kind === "disk"
                icon: "refresh"
                text: Tr.tr("Look again")
                onClicked: root.care.loadBackup()
            }

            TextFieldRow {
                id: path

                visible: root.kind === "folder"
                label: Tr.tr("Folder")
                subtext: Tr.tr("Not on the disk that holds your files: it would be lost with them")
                placeholderText: "/mnt/backup"
            }

            TextFieldRow {
                id: host

                visible: root.far
                label: Tr.tr("Name or address of the computer")
                placeholderText: "nas.local"
            }

            TextFieldRow {
                id: share

                visible: root.kind === "share"
                label: Tr.tr("Name of the shared folder")
                placeholderText: "backup"
            }

            TextFieldRow {
                id: user

                visible: root.far
                label: Tr.tr("User there")
            }

            TextFieldRow {
                id: secret

                visible: root.kind === "share"
                label: Tr.tr("Password of that user")
                secret: true
            }

            TextFieldRow {
                id: folder

                visible: root.far
                label: Tr.tr("Folder there")
                subtext: Tr.tr("Empty: a new one is made")
            }
        }

        Group {
            title: Tr.tr("Password of the backup")

            NoteText {
                text: root.care?.passwordNote ?? ""
            }

            TextFieldRow {
                id: password

                label: Tr.tr("Password")
                subtext: Tr.tr("At least 8 characters. If there are copies at that place already: theirs")
                secret: true
                onAccepted: twice.takeKeys()
            }

            TextFieldRow {
                id: twice

                label: Tr.tr("Once more")
                subtext: twice.text !== "" && twice.text !== password.text ? Tr.tr("They are not the same") : ""
                secret: true
                onAccepted: root.send()
            }
        }

        NoteText {
            bad: true
            text: root.care?.error ?? ""
        }

        FormButtons {
            Layout.topMargin: Tokens.spacing.medium
            nState: root.nState
            accept: root.care?.connecting ? Tr.tr("Connecting...") : Tr.tr("Start the backup")
            ready: root.complete && !root.care?.connecting
            onAccepted: root.send()
        }
    }
}
