// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    property var held: null
    readonly property var st: root.services?.storage ?? null
    readonly property var kinds: ({
            apps: [root.tr("Apps & features"), "apps"],
            documents: [root.tr("Documents"), "folder"],
            pictures: [root.tr("Pictures"), "photo_library"],
            music: [root.tr("Music"), "music_note"],
            videos: [root.tr("Videos"), "play_circle"],
            downloads: [root.tr("Downloads"), "folder"],
            desktop: [root.tr("Desktop"), "monitor"],
            temporary: [root.tr("Temporary files"), "delete"],
            bin: [root.tr("Recycle Bin"), "delete"],
            other: [root.tr("Other"), "storage"]
        })

    Component.onCompleted: {
        root.st?.measure();
        root.st?.look();
        root.services?.care?.loadClean();
    }

    onSysChanged: {
        if (root.sys && !root.held) {
            root.held = root.sys;
            root.held.holdDisks(true);
        }
    }
    Component.onDestruction: {
        root.held?.holdDisks(false);
        root.st?.rest();
    }

    Card {
        page: root
        visible: (root.st?.total ?? 0) > 0

        Label {
            page: root
            text: root.tr("This PC - %1").arg(root.st?.size(root.st.total) ?? "")
            font.weight: Font.DemiBold
        }
        Rectangle {
            y: 32
            width: parent.width
            height: 6
            radius: 3
            color: root.kit?.trackBg ?? "#545454"

            Rectangle {
                width: parent.width * (1 - (root.st?.free ?? 0) / Math.max(1, root.st?.total ?? 1))
                height: 6
                radius: 3
                color: root.kit?.accent ?? "#4cc2ff"
            }
        }
        Label {
            page: root
            y: 48
            text: root.tr("%1 used").arg(root.st?.size(root.st.total - root.st.free) ?? "")
            soft: true
            font.pixelSize: 12
        }
        Label {
            page: root
            y: 48
            anchors.right: parent.right
            text: root.tr("%1 free").arg(root.st?.size(root.st.free) ?? "")
            soft: true
            font.pixelSize: 12
        }
    }

    Repeater {
        model: root.st?.parts ?? []

        LinkRow {
            id: part

            required property var modelData
            readonly property string kind: part.modelData.kind

            page: root
            icon: root.kinds[part.kind]?.[1] ?? "folder"
            title: root.kinds[part.kind]?.[0] ?? part.kind
            sub: part.modelData.size > 0 ? root.st.size(part.modelData.size) : root.tr("Empty")
            external: !["temporary", "bin", "apps"].includes(part.kind)
            onOpened: {
                if (part.kind === "temporary" || part.kind === "bin")
                    root.go(1078, -1);
                else if (part.kind === "apps")
                    root.go(1040, -1);
                else
                    root.services.devices.openPath(part.modelData.path);
            }

            Rectangle {
                x: 58
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 6
                width: Math.max(4, (parent.width - 130) * part.modelData.size / Math.max(1, root.st.total - root.st.free))
                height: 3
                radius: 1.5
                color: root.kit?.accent ?? "#4cc2ff"
            }
        }
    }
    Label {
        page: root
        visible: Boolean(root.st?.measuring)
        topPadding: 8
        soft: true
        text: root.tr("Still measuring. A full disk takes a few minutes.")
    }

    Heading {
        page: root
        text: root.tr("Clean up")
    }
    LinkRow {
        page: root
        icon: "storage"
        title: root.tr("Storage Sense")
        sub: root.services?.care?.rules.on ? root.services.care.cleanText : root.tr("Free up space by itself, by your rules")
        onOpened: root.go(1102, -1)
    }
    LinkRow {
        page: root
        icon: "broom"
        title: root.tr("Temporary files")
        sub: root.tr("Choose what to remove")
        onOpened: root.go(1078, -1)
    }
    LinkRow {
        page: root
        arrow: false
        visible: (root.st?.temporary?.packages ?? 0) > 0
        enabled: Boolean(root.st?.temporary?.canClean) && !root.st.cleaning
        icon: "update"
        title: root.tr("Old versions of installed packages")
        sub: root.st?.temporary?.canClean ? root.tr("%1. Press to remove them; the last three versions stay").arg(root.st.size(root.st.temporary.packages)) : root.tr("%1. Cleaning them needs the package pacman-contrib").arg(root.st?.size(root.st?.temporary?.packages ?? 0) ?? "")
        onOpened: root.st.cleanPackages()
    }

    LinkRow {
        page: root
        arrow: false
        visible: (root.services?.care?.logs ?? 0) > 200 * 1048576
        enabled: !root.services?.care?.cleaning
        icon: "draft"
        title: root.tr("Old logs of the system")
        sub: root.tr("%1. Press to keep only the last four weeks").arg(root.st?.size(root.services?.care?.logs ?? 0) ?? "")
        onOpened: root.services.care.cleanLogs()
    }

    ErrorLabel {
        page: root
        text: root.st?.error || (root.services?.care?.cleanError ?? "")
    }

    Heading {
        page: root
        text: root.tr("Drives")
    }
    LinkRow {
        page: root
        external: true
        icon: "storage"
        title: root.tr("Disk Management")
        sub: root.tr("Drives and partitions")
        onOpened: root.services.session.execApp("diskManagement")
    }

    Label {
        page: root
        visible: (root.sys?.disks.length ?? 0) === 0
        text: root.tr("No drives found")
        soft: true
    }

    Repeater {
        model: root.sys?.disks ?? []

        Card {
            id: disk

            required property var modelData

            page: root

            Label {
                page: root
                width: parent.width - amount.width - 16
                text: disk.modelData.root ? root.tr("System drive (%1)").arg(disk.modelData.mount) : disk.modelData.mount
                font.weight: Font.DemiBold
            }
            Label {
                id: amount

                page: root
                anchors.right: parent.right
                text: disk.modelData.text
                soft: true
                font.pixelSize: 12
            }
            Rectangle {
                y: 32
                width: parent.width
                height: 6
                radius: 3
                color: root.kit?.trackBg ?? "#545454"

                Rectangle {
                    width: Math.max(6, parent.width * Math.min(1, disk.modelData.part))
                    height: 6
                    radius: 3
                    // Windows warns with red when a drive is nearly full
                    color: disk.modelData.part > 0.9 ? (root.kit?.closeHover ?? "#c42b1c") : (root.kit?.accent ?? "#4cc2ff")
                }
            }
        }
    }
}
