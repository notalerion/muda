// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Where the copies go, and their password
Column {
    id: root

    property var kit: null
    property var services: null
    readonly property var care: root.services?.care ?? null

    signal opened(view: string)

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }
    property string kind: "disk"
    property string disk: ""
    readonly property bool far: root.kind === "server" || root.kind === "share"
    readonly property bool complete: password.text.length >= 8 && password.text === twice.text && (root.kind === "disk" ? root.disk !== "" : root.kind === "folder" ? path.text.startsWith("/") : host.text !== "" && (root.kind !== "share" || share.text !== ""))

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
            root.opened("");
        });
    }

    Group {
        kit: root.kit
        title: root.tr("Where to")

        Repeater {
            model: root.care?.kinds ?? []

            Line {
                id: way

                required property var modelData

                kit: root.kit
                icon: way.modelData.icon
                title: way.modelData.text
                sub: way.modelData.sub
                clickable: true
                value: root.kind === way.modelData.value ? "●" : "○"
                onClicked: root.kind = way.modelData.value
            }
        }
    }
    Group {
        kit: root.kit
        title: root.care?.kinds.find(k => k.value === root.kind)?.text ?? ""

        Repeater {
            model: root.kind === "disk" ? root.care?.backup.disks ?? [] : []

            Line {
                id: volume

                required property var modelData

                kit: root.kit
                icon: "hard_drive"
                title: volume.modelData.name
                sub: volume.modelData.mount ? root.tr("%1 free of %2").arg(root.care.size(volume.modelData.free)).arg(root.care.size(volume.modelData.size)) : root.care.size(volume.modelData.size)
                clickable: true
                value: root.disk === volume.modelData.uuid ? "●" : "○"
                onClicked: root.disk = volume.modelData.uuid
            }
        }
        Line {
            visible: root.kind === "disk"
            kit: root.kit
            title: root.care?.backup.disks?.length ? root.tr("Not in the list?") : root.tr("No other disk is there")
            sub: root.tr("Plug it in first")
            actions: [{ text: root.tr("Look again"), run: () => root.care.loadBackup() }]
        }
        Entry {
            id: path

            visible: root.kind === "folder"
            kit: root.kit
            title: root.tr("Folder, not on the disk that holds your files")
            hint: "/mnt/backup"
        }
        Entry {
            id: host

            visible: root.far
            kit: root.kit
            title: root.tr("Name or address of the computer")
            hint: "nas.local"
        }
        Entry {
            id: share

            visible: root.kind === "share"
            kit: root.kit
            title: root.tr("Name of the shared folder")
            hint: "backup"
        }
        Entry {
            id: user

            visible: root.far
            kit: root.kit
            title: root.tr("User there")
        }
        Entry {
            id: secret

            visible: root.kind === "share"
            kit: root.kit
            secret: true
            title: root.tr("Password of that user")
        }
        Entry {
            id: folder

            visible: root.far
            kit: root.kit
            title: root.tr("Folder there. Empty: a new one is made")
        }
    }
    Group {
        kit: root.kit
        title: root.tr("Password of the backup")

        Words {
            kit: root.kit
            text: root.care?.passwordNote ?? ""
        }
        Entry {
            id: password

            kit: root.kit
            secret: true
            title: root.tr("Password, at least 8 characters")
        }
        Entry {
            id: twice

            kit: root.kit
            secret: true
            wrong: text !== "" && text !== password.text
            title: root.tr("Once more")
            onAccepted: root.send()
        }
    }
    Words {
        kit: root.kit
        bad: true
        text: root.care?.error ?? ""
    }
    Pill {
        x: 18
        kit: root.kit
        enabled: root.complete && !root.care?.connecting
        text: root.care?.connecting ? root.tr("Connecting...") : root.tr("Start the backup")
        onClicked: root.send()
    }
}
