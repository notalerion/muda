// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

RowsPage {
    id: root

    readonly property var st: SettingsKit.services?.storage ?? null
    readonly property var care: SettingsKit.services?.care ?? null
    readonly property var devices: SettingsKit.services?.devices ?? null
    readonly property var disks: SettingsKit.services?.disks ?? null
    readonly property var temp: root.st?.temporary ?? null
    readonly property var words: ({
            apps: Tr.tr("Programs and system"), documents: Tr.tr("Documents"), pictures: Tr.tr("Pictures"), music: Tr.tr("Music"), videos: Tr.tr("Videos"),
            downloads: Tr.tr("Downloads"), desktop: Tr.tr("Desktop"), temporary: Tr.tr("Temporary files"), bin: Tr.tr("Bin"), other: Tr.tr("Other files of yours")
        })
    readonly property var icons: ({
            apps: "apps", pictures: "photo_library", music: "music_note", videos: "play_circle", desktop: "monitor", temporary: "delete", bin: "delete", other: "hard_drive"
        })
    readonly property var withoutFolder: ["temporary", "bin", "apps"]
    property var ticked: null
    readonly property var chosen: root.ticked ?? (root.temp?.items ?? []).filter(i => i.safe).map(i => i.id)
    readonly property real sum: (root.temp?.items ?? []).filter(i => root.chosen.includes(i.id)).reduce((n, i) => n + i.size, 0)

    function size(bytes: real): string {
        return root.st?.size(bytes) ?? "";
    }

    function showLargest(kind: string): void {
        root.st.kind = kind;
        root.nState.openSubPage("hardware/LargestPage.qml");
    }

    title: Tr.tr("Storage")
    reads: root.disks

    Component.onCompleted: {
        root.st?.measure();
        root.st?.look();
        root.care?.loadClean();
    }
    Component.onDestruction: root.st?.rest()

    Group {
        first: true

        LevelRow {
            readonly property real total: root.st?.total ?? 0
            readonly property real free: root.st?.free ?? 0

            visible: total > 0
            label: Tr.tr("Disk of your files")
            value: Tr.tr("%1 free of %2").arg(root.size(free)).arg(root.size(total))
            headline: Tr.tr("%1 free").arg(root.size(free))
            detail: Tr.tr("%1 of %2 used").arg(root.size(total - free)).arg(root.size(total))
            level: 1 - free / Math.max(1, total)
        }

        RowTable {
            page: root
            table: [{ icon: "hard_drive", text: Tr.tr("Disks"), about: Tr.tr("Partitions, their names, and which open at every start"), page: "hardware/DisksPage.qml" }]
        }
    }

    SettingRows {
        visible: (root.disks?.lasting.length ?? 0) > 0
        title: Tr.tr("Health of the disks")
        table: [
            {
                each: () => root.disks?.lasting,
                row: disk => ({ icon: disk.fault ? "error" : "hard_drive", text: root.disks.called(disk), about: root.size(disk.size), value: root.disks.healthOf(disk) })
            }
        ]
    }

    SettingRows {
        visible: (root.devices?.drives.length ?? 0) > 0
        title: Tr.tr("USB drives")
        table: [
            {
                each: () => root.devices?.drives,
                row: drive => ({
                    id: drive.id, icon: "hard_drive", text: drive.name,
                    about: [root.devices.limitText(drive), drive.volumes.map(v => `${root.devices.title(v, null)} (${root.size(v.size)})`).join(", ")].filter(Boolean).join(" · "),
                    actions: [
                        { text: Tr.tr("Open"), off: drive.volumes.length === 0, run: () => root.devices.open(drive.volumes[0].device) },
                        { text: Tr.tr("Eject"), off: root.devices.ejecting !== "", run: () => root.devices.eject(drive.id) },
                        { text: Tr.tr("Format..."), run: () => SettingsKit.services.disks.format(drive.id) }
                    ]
                })
            }
        ]
    }

    SettingRows {
        title: Tr.tr("What takes the space")
        page: root
        table: [
            {
                each: () => root.st?.parts,
                row: part => ({
                    id: part.kind, icon: root.icons[part.kind] ?? "folder", text: root.words[part.kind] ?? part.kind,
                    value: part.size > 0 ? root.size(part.size) : Tr.tr("Empty"), level: part.size / Math.max(1, root.st.total - root.st.free),
                    actions: root.withoutFolder.includes(part.kind) ? [] : [{ text: Tr.tr("Largest files"), run: () => root.showLargest(part.kind) }, { text: Tr.tr("Open"), run: () => root.devices.openPath(part.path) }]
                })
            },
            {
                icon: "file_copy", text: Tr.tr("Files that are there twice"), about: Tr.tr("Copies of photos and downloads, to choose from"),
                page: "hardware/SameFilesPage.qml"
            },
            { note: () => root.st?.measuring ? Tr.tr("Still measuring. A full disk takes a few minutes.") : "" }
        ]
    }

    SettingRows {
        visible: root.care?.available ?? false
        title: Tr.tr("Clean by itself")
        table: [
            { icon: "broom", text: Tr.tr("Clean by itself"), about: () => root.care?.cleanText ?? "", get: () => root.care?.rules.on, set: on => root.care.setRule("on", on) },
            { icon: "schedule", text: Tr.tr("When"), choices: () => root.care?.cleanTimes ?? [], get: () => root.care?.rules.every, set: value => root.care.setRule("every", value) },
            {
                each: () => root.care?.cleanRules,
                row: one => ({ text: one.title, about: one.sub, choices: root.care.ages, get: () => root.care.rules[one.key], set: value => root.care.setRule(one.key, value) })
            },
            {
                icon: "broom", text: Tr.tr("Old packages, once a week"), about: Tr.tr("The last three versions stay. Asks for your password"),
                shown: () => root.care?.packagesAlone !== null, get: () => root.care?.packagesAlone, set: on => root.care.setPackagesAlone(on)
            },
            {
                icon: "cleaning_services", text: () => root.care?.cleaning ? Tr.tr("Removing...") : Tr.tr("Clean by these rules now"),
                about: () => !root.care?.toClean ? Tr.tr("One moment...") : root.care.toClean.length === 0 ? Tr.tr("Nothing is old enough") : root.care.toClean.map(i => `${i.title}: ${root.care.size(i.size)} (${i.names.slice(0, 3).join(", ")}${i.count > 3 ? "..." : ""})`).join("\n"),
                off: () => !root.care?.toClean?.length || root.care.cleaning, run: () => root.care.cleanNow()
            },
            { note: () => root.care?.cleanError ?? "", bad: true }
        ]
    }

    SettingRows {
        title: Tr.tr("Clean up")
        table: [
            {
                note: () => root.temp ? Tr.tr("Programs make these files again when they need them. Some take long to come back, such as downloaded packages. Close a program before you remove its files.") : root.st?.error ? "" : Tr.tr("Looking for temporary files...")
            },
            { note: () => root.st?.error, bad: true },
            {
                each: () => root.temp?.items,
                row: file => {
                    const thumbnails = file.id === "thumbnails";
                    return {
                        id: file.id, text: thumbnails ? Tr.tr("Thumbnails") : file.id,
                        about: [root.size(file.size), thumbnails ? Tr.tr("Small previews of pictures and videos") : ""].filter(Boolean).join("  ·  "),
                        ticks: true,
                        get: () => root.chosen.includes(file.id), set: on => root.ticked = on ? [...root.chosen, file.id] : root.chosen.filter(i => i !== file.id)
                    };
                }
            },
            {
                text: () => root.st?.cleaning ? Tr.tr("Removing...") : Tr.tr("Remove the chosen temporary files"),
                about: () => Tr.tr("%1 chosen. Close the programs they belong to first").arg(root.size(root.sum)),
                shown: () => (root.temp?.items.length ?? 0) > 0, off: () => root.sum === 0 || Boolean(root.st?.cleaning), sure: Tr.tr("Press again to remove them for good"),
                of: () => root.chosen,
                run: () => {
                    root.st.clean(root.chosen);
                    root.ticked = [];
                }
            },
            {
                text: Tr.tr("Empty the bin"), about: () => [root.size(root.st?.binTotal ?? 0), root.st?.binWhere].filter(Boolean).join("  ·  "),
                shown: () => (root.temp?.bin ?? 0) > 0, off: () => !root.st?.binSeen, sure: Tr.tr("Press again to delete what is in it for good"),
                of: () => root.temp?.binToken,
                run: () => root.st.emptyBin(root.temp?.binToken)
            },
            {
                icon: "update", text: Tr.tr("Old versions of installed packages"),
                about: () => root.temp?.canClean ? Tr.tr("%1. It asks for your password; the last three versions stay").arg(root.size(root.temp.packages)) : Tr.tr("Cleaning them needs the package pacman-contrib"),
                shown: () => (root.temp?.packages ?? 0) > 0, off: () => !root.temp?.canClean || Boolean(root.st?.cleaning),
                run: () => root.st.cleanPackages()
            },
            {
                icon: "description", text: Tr.tr("Old logs of the system"),
                about: () => Tr.tr("%1. The last four weeks stay; asks for your password").arg(root.care?.size(root.care.logs) ?? ""),
                shown: () => (root.care?.logs ?? 0) > 200 * 1048576, off: () => root.care?.cleaning,
                run: () => root.care.cleanLogs()
            }
        ]
    }
}
