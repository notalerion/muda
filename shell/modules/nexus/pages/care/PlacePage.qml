// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

// Where the backup goes, and its password
PageBase {
    id: root

    readonly property var care: SettingsKit.services?.care ?? null
    property string kind: "disk"
    property string disk: ""
    readonly property bool complete: password.field.text.length >= 8 && password.field.text === twice.field.text && (root.kind === "disk" ? root.disk !== "" : root.kind === "folder" ? path.field.text.startsWith("/") : host.field.text !== "" && (root.kind !== "share" || share.field.text !== ""))

    title: Tr.tr("Place of the backup")
    isSubPage: true
    Component.onCompleted: root.care?.loadBackup()

    function send(): void {
        const disk = root.care.backup.disks.find(d => d.uuid === root.disk);
        root.care.connect({
            kind: root.kind,
            uuid: root.disk,
            name: disk?.name ?? "",
            path: root.kind === "server" || root.kind === "share" ? folder.field.text : path.field.text,
            user: user.field.text,
            host: host.field.text,
            share: share.field.text
        }, password.field.text, secret.field.text, () => {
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

        SectionHeader {
            first: true
            text: Tr.tr("Where to")
        }

        Repeater {
            model: root.care?.kinds ?? []

            RowButton {
                required property var modelData
                required property int index

                first: index === 0
                last: index === root.care.kinds.length - 1
                icon: modelData.icon
                text: modelData.text
                subtext: modelData.sub
                trailingIcon: root.kind === modelData.value ? "check_circle" : ""
                onClicked: root.kind = modelData.value
            }
        }

        SectionHeader {
            text: root.care?.kinds.find(k => k.value === root.kind)?.text ?? ""
        }

        InfoRow {
            visible: root.kind === "disk" && (root.care?.backup.disks ?? []).length === 0
            first: true
            last: true
            label: Tr.tr("No other disk is there")
            subtext: Tr.tr("Plug one in, then press Look again")
            value: ""
        }

        Repeater {
            model: root.kind === "disk" ? root.care?.backup.disks ?? [] : []

            RowButton {
                required property var modelData
                required property int index

                first: index === 0
                icon: modelData.removable ? "usb" : "hard_drive"
                text: modelData.name
                subtext: modelData.mount ? Tr.tr("%1 free of %2").arg(root.care.size(modelData.free)).arg(root.care.size(modelData.size)) : root.care.size(modelData.size)
                trailingIcon: root.disk === modelData.uuid ? "check_circle" : ""
                onClicked: root.disk = modelData.uuid
            }
        }

        RowButton {
            visible: root.kind === "disk"
            last: true
            icon: "refresh"
            text: Tr.tr("Look again")
            onClicked: root.care.loadBackup()
        }

        TextFieldRow {
            id: path

            visible: root.kind === "folder"
            first: true
            last: true
            label: Tr.tr("Folder")
            subtext: Tr.tr("Not on the disk that holds your files: it would be lost with them")
            placeholderText: "/mnt/backup"
        }

        TextFieldRow {
            id: host

            visible: root.kind === "server" || root.kind === "share"
            first: true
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

            visible: host.visible
            label: Tr.tr("User there")
        }

        TextFieldRow {
            id: secret

            visible: root.kind === "share"
            label: Tr.tr("Password of that user")
            field.echoMode: TextInput.Password
        }

        TextFieldRow {
            id: folder

            visible: host.visible
            last: true
            label: Tr.tr("Folder there")
            subtext: Tr.tr("Empty: a new one is made")
        }

        SectionHeader {
            text: Tr.tr("Password of the backup")
        }

        NoteText {
            text: root.care?.passwordNote ?? ""
        }

        TextFieldRow {
            id: password

            first: true
            label: Tr.tr("Password")
            subtext: Tr.tr("At least 8 characters. If there are copies at that place already: theirs")
            field.echoMode: TextInput.Password
        }

        TextFieldRow {
            id: twice

            last: true
            label: Tr.tr("Once more")
            subtext: field.text !== "" && field.text !== password.field.text ? Tr.tr("They are not the same") : ""
            field.echoMode: TextInput.Password
            field.onAccepted: {
                if (root.complete)
                    root.send();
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
