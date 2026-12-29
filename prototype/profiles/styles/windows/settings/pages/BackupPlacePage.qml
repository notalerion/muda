// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// "Add a drive": where the copies go, and their password
Page {
    id: root

    readonly property var care: root.services?.care ?? null
    property string kind: "disk"
    property string disk: ""
    readonly property bool far: root.kind === "server" || root.kind === "share"
    readonly property bool complete: password.text.length >= 8 && password.text === twice.text && (root.kind === "disk" ? root.disk !== "" : root.kind === "folder" ? path.text.startsWith("/") : host.text !== "" && (root.kind !== "share" || share.text !== ""))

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
            password.text = twice.text = secret.text = "";
            root.care.start();
            root.nState.goBack();
        });
    }

    ComboRow {
        page: root
        z: 9
        icon: "storage"
        title: root.tr("Where to")
        sub: root.care?.kinds.find(k => k.value === root.kind)?.sub ?? ""
        choices: root.care?.kinds ?? []
        value: root.kind
        onPicked: value => root.kind = value
    }
    Heading {
        page: root
        visible: root.kind === "disk"
        text: root.tr("Select a drive")
    }
    Repeater {
        model: root.kind === "disk" ? root.care?.backup.disks ?? [] : []

        CheckRow {
            required property var modelData

            page: root
            title: modelData.name
            sub: modelData.mount ? root.tr("%1 free of %2").arg(root.care.size(modelData.free)).arg(root.care.size(modelData.size)) : root.care.size(modelData.size)
            on: root.disk === modelData.uuid
            onClicked: root.disk = modelData.uuid
        }
    }
    LinkRow {
        page: root
        visible: root.kind === "disk"
        arrow: false
        icon: "usb"
        title: root.care?.backup.disks?.length ? root.tr("Look again") : root.tr("No other disk is there. Plug one in, then press here")
        onOpened: root.care.loadBackup()
    }
    Card {
        page: root
        visible: root.kind === "folder" || root.far

        Column {
            width: parent.width
            spacing: 12

            Field {
                id: path

                page: root
                visible: root.kind === "folder"
                width: parent.width
                label: root.tr("Folder. Not on the disk that holds your files: it would be lost with them")
                hint: "/mnt/backup"
            }
            Field {
                id: host

                page: root
                visible: root.far
                label: root.tr("Name or address of the computer")
                hint: "nas.local"
            }
            Field {
                id: share

                page: root
                visible: root.kind === "share"
                label: root.tr("Name of the shared folder")
                hint: "backup"
            }
            Field {
                id: user

                page: root
                visible: root.far
                label: root.tr("User there")
            }
            Field {
                id: secret

                page: root
                visible: root.kind === "share"
                secret: true
                label: root.tr("Password of that user")
            }
            Field {
                id: folder

                page: root
                visible: root.far
                label: root.tr("Folder there. Empty: a new one is made")
            }
        }
    }

    Heading {
        page: root
        text: root.tr("Password of the backup")
    }
    Card {
        page: root

        Column {
            width: parent.width
            spacing: 12

            Label {
                page: root
                width: parent.width
                wrapMode: Text.Wrap
                soft: true
                text: root.care?.passwordNote ?? ""
            }
            Field {
                id: password

                page: root
                secret: true
                label: root.tr("Password, at least 8 characters")
            }
            Field {
                id: twice

                page: root
                secret: true
                wrong: text !== "" && text !== password.text
                label: root.tr("Once more")
                onAccepted: root.send()
            }
        }
    }
    ErrorLabel {
        page: root
        text: root.care?.error ?? ""
    }
    PushButton {
        page: root
        primary: true
        enabled: root.complete && !root.care?.connecting
        text: root.care?.connecting ? root.tr("Connecting...") : root.tr("Start the backup")
        onClicked: root.send()
    }
}
