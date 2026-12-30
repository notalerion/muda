// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// What takes the space, what can go, and the disks with their partitions
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var st: root.services?.storage ?? null
    readonly property var disks: root.services?.disks ?? null
    readonly property var care: root.services?.care ?? null
    readonly property var temp: root.st?.temporary ?? null
    readonly property var kinds: ({
            apps: [root.tr("Apps"), "apps"],
            documents: [root.tr("Documents"), "folder"],
            pictures: [root.tr("Pictures"), "photo_library"],
            music: [root.tr("Music"), "music_note"],
            videos: [root.tr("Videos"), "play_circle"],
            downloads: [root.tr("Downloads"), "folder"],
            desktop: [root.tr("Desktop"), "monitor"],
            temporary: [root.tr("Temporary files"), "delete"],
            bin: [root.tr("Recycle Bin"), "delete"],
            other: [root.tr("Other"), "hard_drive"]
        })
    // Which temporary files go; null: as suggested
    property var ticked: null
    property bool binTicked: false
    readonly property var chosen: root.ticked ?? (root.temp?.items ?? []).filter(i => i.safe).map(i => i.id)
    readonly property real sum: (root.temp?.items ?? []).filter(i => root.chosen.includes(i.id)).reduce((n, i) => n + i.size, 0) + (root.binTicked ? root.temp?.binSize ?? 0 : 0)
    property bool sure: false
    // The device whose row is open
    property string opened: ""
    property var held: null
    property var heldDisks: null

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function called(p: var): string {
        return p.free ? root.tr("Unallocated") : p.label || (p.mounts.includes("/") ? root.tr("System") : p.mounts[0]?.split("/").pop()) || p.fs || p.kind || root.tr("Without a name");
    }

    function about(p: var): string {
        return [p.device, p.fs, p.mounts.join(", "), p.swap ? root.tr("Swap") : "", p.locked ? root.tr("Encrypted") : "", p.avail >= 0 ? root.tr("%1 free").arg(root.st.size(p.avail)) : ""].filter(Boolean).join(" · ");
    }

    Component.onCompleted: {
        root.st?.measure();
        root.st?.look();
        root.care?.loadClean();
        root.heldDisks = root.disks;
        root.heldDisks?.hold(true);
    }
    onSysChanged: {
        if (root.sys && !root.held) {
            root.held = root.sys;
            root.held.holdDisks(true);
        }
    }
    Component.onDestruction: {
        root.held?.holdDisks(false);
        root.heldDisks?.hold(false);
        root.st?.rest();
    }

    Column {
        width: parent.width
        visible: (root.st?.total ?? 0) > 0
        spacing: 8

        Text {
            x: 18
            text: root.tr("%1 free").arg(root.st?.size(root.st.free) ?? "")
            color: root.kit?.fg ?? "#f2f2f2"
            font {
                family: root.kit?.dotFont ?? "Doto"
                pixelSize: 48
                weight: Font.Black
                variableAxes: ({ "ROND": 100, "wght": 900 })
            }
        }
        Dots {
            x: 18
            width: parent.width - 36
            kit: root.kit
            level: 1 - (root.st?.free ?? 0) / Math.max(1, root.st?.total ?? 1)
        }
        Words {
            kit: root.kit
            text: root.tr("%1 of %2 used").arg(root.st?.size(root.st.total - root.st.free) ?? "").arg(root.st?.size(root.st.total) ?? "")
        }
    }

    Group {
        kit: root.kit
        visible: (root.services?.devices?.drives.length ?? 0) > 0
        title: root.tr("USB drives")

        Repeater {
            model: root.services?.devices?.drives ?? []

            Line {
                id: drive

                required property var modelData

                kit: root.kit
                icon: "hard_drive"
                title: drive.modelData.name
                sub: drive.modelData.volumes.map(v => `${root.services.devices.title(v, null)} (${root.st?.size(v.size) ?? ""})`).join(", ")
                actions: [
                    { text: root.tr("Open"), run: () => root.services.devices.open(drive.modelData.volumes[0].device) },
                    { text: root.tr("Eject"), off: root.services.devices.ejecting !== "", run: () => root.services.devices.eject(drive.modelData.id) }
                ]
            }
        }
    }

    Group {
        kit: root.kit
        title: root.tr("What takes the space")

        Repeater {
            model: root.st?.parts ?? []

            Line {
                id: part

                required property var modelData
                readonly property string kind: part.modelData.kind

                kit: root.kit
                icon: root.kinds[part.kind]?.[1] ?? "folder"
                title: root.kinds[part.kind]?.[0] ?? part.kind
                value: part.modelData.size > 0 ? root.st.size(part.modelData.size) : root.tr("Empty")
                actions: ["temporary", "bin", "apps"].includes(part.kind) ? [] : [{ text: root.tr("Open"), run: () => root.services.devices.openPath(part.modelData.path) }]
            }
        }
        Words {
            kit: root.kit
            text: root.st?.measuring ? root.tr("Still measuring. A full disk takes a few minutes.") : ""
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Clean up")

        Words {
            kit: root.kit
            text: root.temp ? root.tr("Programs make these files again when they need them. Some take long to come back, such as downloaded packages. Close a program before you remove its files.") : root.tr("Looking for temporary files...")
        }
        Line {
            kit: root.kit
            visible: sub !== ""
            bad: true
            title: root.tr("That did not work")
            sub: root.st?.error ?? ""
        }
        Toggle {
            kit: root.kit
            visible: (root.temp?.bin ?? 0) > 0
            title: `${root.tr("Recycle Bin")} · ${root.st?.size(root.temp?.binSize ?? 0) ?? ""}`
            sub: root.tr("%1 items. They cannot be brought back afterwards").arg(root.temp?.bin ?? 0)
            on: root.binTicked
            onMoved: v => {
                root.sure = false;
                root.binTicked = v;
            }
        }
        Repeater {
            model: root.temp?.items ?? []

            Toggle {
                id: file

                required property var modelData

                kit: root.kit
                title: `${file.modelData.id === "thumbnails" ? root.tr("Thumbnails") : file.modelData.id} · ${root.st.size(file.modelData.size)}`
                sub: file.modelData.id === "thumbnails" ? root.tr("Small previews of pictures and videos") : ""
                on: root.chosen.includes(file.modelData.id)
                onMoved: v => {
                    root.sure = false;
                    root.ticked = v ? [...root.chosen, file.modelData.id] : root.chosen.filter(i => i !== file.modelData.id);
                }
            }
        }
        Line {
            kit: root.kit
            visible: root.temp !== null
            icon: "delete"
            title: root.sure ? root.tr("Remove these files for good?") : root.tr("Total selected: %1").arg(root.st?.size(root.sum) ?? "")
            sub: root.sure ? [...(root.binTicked ? [root.tr("Recycle Bin")] : []), ...root.chosen].join(", ") : ""
            actions: !root.sure ? [{ text: root.st?.cleaning ? root.tr("Removing...") : root.tr("Remove files"), off: root.sum === 0 || Boolean(root.st?.cleaning), run: () => root.sure = true }] : [
                { text: root.tr("Cancel"), run: () => root.sure = false },
                {
                    text: root.tr("Remove files"),
                    bad: true,
                    run: () => {
                        if (root.binTicked)
                            root.st.emptyBin();
                        if (root.chosen.length > 0)
                            root.st.clean(root.chosen);
                        root.ticked = [];
                        root.binTicked = false;
                        root.sure = false;
                    }
                }
            ]
        }
        Line {
            kit: root.kit
            visible: (root.temp?.packages ?? 0) > 0
            icon: "update"
            title: root.tr("Old versions of installed packages")
            sub: root.temp?.canClean ? root.tr("The last three versions stay") : root.tr("Cleaning them needs the package pacman-contrib")
            value: root.st?.size(root.temp?.packages ?? 0) ?? ""
            actions: [{ text: root.tr("Clean"), off: !root.temp?.canClean || Boolean(root.st?.cleaning), run: () => root.st.cleanPackages() }]
        }
    }

    Group {
        kit: root.kit
        visible: root.care?.available ?? false
        title: root.tr("Clean by itself")

        Toggle {
            kit: root.kit
            title: root.tr("Clean by itself")
            sub: root.care?.cleanText ?? ""
            on: Boolean(root.care?.rules.on)
            onMoved: v => root.care.setRule("on", v)
        }
        Choice {
            kit: root.kit
            title: root.tr("When")
            choices: root.care?.cleanTimes ?? []
            value: root.care?.rules.every ?? null
            onPicked: v => root.care.setRule("every", v)
        }
        Repeater {
            model: root.care?.cleanRules ?? []

            Choice {
                id: rule

                required property var modelData

                kit: root.kit
                title: rule.modelData.title
                sub: rule.modelData.sub
                choices: root.care.ages
                value: root.care.rules[rule.modelData.key] ?? null
                onPicked: v => root.care.setRule(rule.modelData.key, v)
            }
        }
        Toggle {
            visible: root.care?.packagesAlone !== null
            kit: root.kit
            title: root.tr("Old packages, once a week")
            sub: root.tr("The last three versions stay. Asks for your password")
            on: Boolean(root.care?.packagesAlone)
            onMoved: v => root.care.setPackagesAlone(v)
        }
        Line {
            kit: root.kit
            icon: "delete"
            title: root.tr("What would go now")
            sub: root.care?.cleanError || (!root.care?.toClean ? root.tr("One moment...") : root.care.toClean.length === 0 ? root.tr("Nothing is old enough") : root.care.toClean.map(i => `${i.title}: ${root.st.size(i.size)}`).join(" · "))
            actions: [{ text: root.care?.cleaning ? root.tr("Removing...") : root.tr("Clean now"), off: !root.care?.toClean?.length || Boolean(root.care?.cleaning), run: () => root.care.cleanNow() }]
        }
        Line {
            visible: (root.care?.logs ?? 0) > 200 * 1048576
            kit: root.kit
            icon: "draft"
            title: root.tr("Old logs of the system")
            sub: root.tr("The last four weeks stay")
            value: root.st?.size(root.care?.logs ?? 0) ?? ""
            actions: [{ text: root.tr("Clean"), off: Boolean(root.care?.cleaning), run: () => root.care.cleanLogs() }]
        }
    }

    // Without the module or UDisks2: at least how full they are
    Group {
        kit: root.kit
        visible: !root.disks || root.disks.missing
        title: root.tr("Disks")

        Words {
            kit: root.kit
            text: root.tr("Partitions need the module Disk Management and the package udisks2.")
        }
        Repeater {
            model: root.sys?.disks ?? []

            Line {
                id: plain

                required property var modelData

                kit: root.kit
                icon: "hard_drive"
                title: plain.modelData.mount
                value: plain.modelData.text
            }
        }
    }
    Line {
        kit: root.kit
        visible: sub !== "" && !root.disks?.missing
        bad: true
        title: root.tr("That did not work")
        sub: root.disks?.error ?? ""
    }
    Repeater {
        model: root.disks?.missing ? [] : root.disks?.disks ?? []

        Group {
            id: disk

            required property var modelData

            kit: root.kit
            title: disk.modelData.name || disk.modelData.device

            Words {
                kit: root.kit
                text: [disk.modelData.device, root.st?.size(disk.modelData.size), disk.modelData.table.toUpperCase(), disk.modelData.kind === "removable" ? root.tr("Removable") : ""].filter(Boolean).join(" · ")
            }
            // The partitions side by side, as wide as they are large
            Row {
                id: bar

                readonly property var parts: disk.modelData.parts
                readonly property real room: width - spacing * (parts.length - 1) - 24 * parts.length

                x: 18
                width: parent.width - 36
                height: 44
                spacing: 4

                Repeater {
                    model: bar.parts

                    Rectangle {
                        id: slice

                        required property var modelData

                        width: 24 + Math.max(0, bar.room) * slice.modelData.size / Math.max(1, disk.modelData.size)
                        height: 32
                        radius: 8
                        clip: true
                        color: "transparent"
                        border.width: 1
                        border.color: (!slice.modelData.free && root.opened === slice.modelData.device ? root.kit?.fg : root.kit?.inputBorder) ?? "#2a2a2a"

                        Dots {
                            x: 9
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 14
                            // Nobody knows how full one is that is not mounted
                            visible: slice.modelData.avail >= 0
                            kit: root.kit
                            level: 1 - slice.modelData.avail / Math.max(1, slice.modelData.size)
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: !slice.modelData.free
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.opened = root.opened === slice.modelData.device ? "" : slice.modelData.device
                        }
                    }
                }
            }
            Repeater {
                model: disk.modelData.parts

                Column {
                    id: volume

                    required property var modelData
                    readonly property bool mounted: volume.modelData.mounts.length > 0
                    readonly property bool open: !volume.modelData.free && root.opened === volume.modelData.device

                    width: parent?.width ?? 0

                    Line {
                        kit: root.kit
                        icon: volume.modelData.free ? "" : "hard_drive"
                        clickable: !volume.modelData.free
                        title: root.called(volume.modelData)
                        sub: volume.modelData.free ? "" : root.about(volume.modelData)
                        value: root.st?.size(volume.modelData.size) ?? ""
                        onClicked: root.opened = volume.open ? "" : volume.modelData.device
                    }
                    Loader {
                        width: parent.width
                        active: volume.open
                        visible: active

                        sourceComponent: Column {
                            Line {
                                kit: root.kit
                                title: volume.mounted ? root.tr("Mounted") : root.tr("Not mounted")
                                sub: volume.modelData.system ? root.tr("The running system is on it") : volume.modelData.locked ? root.tr("Open it in the file manager and type its password.") : ""
                                actions: [
                                    ...(volume.mounted ? [{ text: root.tr("Open"), run: () => root.services.devices.openPath(volume.modelData.mounts[0]) }] : []),
                                    volume.mounted ? { text: root.tr("Unmount"), off: volume.modelData.system || root.disks.busy, run: () => root.disks.unmount(volume.modelData.device) } : { text: root.tr("Mount"), off: !volume.modelData.ends || root.disks.busy, run: () => root.disks.mount(volume.modelData.device) }
                                ]
                            }
                            Toggle {
                                kit: root.kit
                                enabled: !root.disks.busy && (volume.modelData.start ? volume.modelData.startOurs : !volume.modelData.system && volume.modelData.ends)
                                title: root.tr("Mount at start")
                                on: volume.modelData.start
                                onMoved: v => root.disks.start(volume.modelData.device, v)
                            }
                            Entry {
                                id: label

                                kit: root.kit
                                visible: volume.modelData.names
                                title: root.tr("Name, then Enter")
                                text: volume.modelData.label
                                input.maximumLength: Math.max(1, volume.modelData.longest)
                                onAccepted: root.disks.label(volume.modelData.device, text.trim())
                            }
                            Line {
                                kit: root.kit
                                title: root.tr("Format, resize, delete")
                                sub: root.tr("Not yet")
                                opacity: 0.4
                            }
                        }
                    }
                }
            }
        }
    }
}
