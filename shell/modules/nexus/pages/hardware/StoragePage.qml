// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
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

    onChosenChanged: remove.sure = false

    title: Tr.tr("Storage")
    isSubPage: true

    Component.onCompleted: {
        root.st?.measure();
        root.st?.look();
        root.care?.loadClean();
        root.disks?.hold(true);
    }
    Component.onDestruction: {
        root.st?.rest();
        root.disks?.hold(false);
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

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

            NavRow {
                icon: "hard_drive"
                text: Tr.tr("Disks")
                subtext: Tr.tr("Partitions, their names, and which open at every start")
                onClicked: root.nState.openSubPage("hardware/DisksPage.qml")
            }
        }

        Group {
            visible: (root.disks?.lasting.length ?? 0) > 0
            title: Tr.tr("Health of the disks")

            Repeater {
                model: root.disks?.lasting ?? []

                InfoRow {
                    id: disk

                    required property var modelData

                    icon: disk.modelData.fault ? "error" : "hard_drive"
                    label: root.disks.called(disk.modelData)
                    subtext: root.size(disk.modelData.size)
                    value: root.disks.healthOf(disk.modelData)
                }
            }
        }

        Group {
            visible: (root.devices?.drives.length ?? 0) > 0
            title: Tr.tr("USB drives")

            Repeater {
                model: root.devices?.drives ?? []

                InfoRow {
                    id: drive

                    required property var modelData

                    icon: "hard_drive"
                    label: drive.modelData.name
                    subtext: [root.devices.limitText(drive.modelData), drive.modelData.volumes.map(v => `${root.devices.title(v, null)} (${root.size(v.size)})`).join(", ")].filter(Boolean).join(" · ")
                    actions: [
                        { text: Tr.tr("Open"), off: drive.modelData.volumes.length === 0, run: () => root.devices.open(drive.modelData.volumes[0].device) },
                        { text: Tr.tr("Eject"), off: root.devices.ejecting !== "", run: () => root.devices.eject(drive.modelData.id) },
                        { text: Tr.tr("Format..."), run: () => SettingsKit.services.disks.format(drive.modelData.id) }
                    ]
                }
            }
        }

        Group {
            title: Tr.tr("What takes the space")

            Repeater {
                model: root.st?.parts ?? []

                InfoRow {
                    id: part

                    required property var modelData

                    icon: root.icons[part.modelData.kind] ?? "folder"
                    label: root.words[part.modelData.kind] ?? part.modelData.kind
                    value: part.modelData.size > 0 ? root.size(part.modelData.size) : Tr.tr("Empty")
                    level: part.modelData.size / Math.max(1, root.st.total - root.st.free)
                    actions: root.withoutFolder.includes(part.modelData.kind) ? [] : [{ text: Tr.tr("Largest files"), run: () => root.showLargest(part.modelData.kind) }, { text: Tr.tr("Open"), run: () => root.devices.openPath(part.modelData.path) }]
                }
            }

            NavRow {
                icon: "file_copy"
                text: Tr.tr("Files that are there twice")
                subtext: Tr.tr("Copies of photos and downloads, to choose from")
                onClicked: root.nState.openSubPage("hardware/SameFilesPage.qml")
            }

            NoteText {
                text: root.st?.measuring ? Tr.tr("Still measuring. A full disk takes a few minutes.") : ""
            }
        }

        Group {
            visible: root.care?.available ?? false
            title: Tr.tr("Clean by itself")

            ToggleRow {
                icon.name: "broom"
                text: Tr.tr("Clean by itself")
                subtext: root.care?.cleanText ?? ""
                checked: Boolean(root.care?.rules.on)
                onToggled: root.care.setRule("on", checked)
            }

            ChoiceRow {
                icon: "schedule"
                label: Tr.tr("When")
                choices: root.care?.cleanTimes ?? []
                value: root.care?.rules.every
                onPicked: value => root.care.setRule("every", value)
            }

            Repeater {
                model: root.care?.cleanRules ?? []

                ChoiceRow {
                    required property var modelData

                    label: modelData.title
                    subtext: modelData.sub
                    choices: root.care.ages
                    value: root.care.rules[modelData.key]
                    onPicked: value => root.care.setRule(modelData.key, value)
                }
            }

            ToggleRow {
                visible: root.care?.packagesAlone !== null
                icon.name: "broom"
                text: Tr.tr("Old packages, once a week")
                subtext: Tr.tr("The last three versions stay. Asks for your password")
                checked: Boolean(root.care?.packagesAlone)
                onToggled: root.care.setPackagesAlone(checked)
            }

            RowButton {
                icon: "cleaning_services"
                text: root.care?.cleaning ? Tr.tr("Removing...") : Tr.tr("Clean by these rules now")
                subtext: !root.care?.toClean ? Tr.tr("One moment...") : root.care.toClean.length === 0 ? Tr.tr("Nothing is old enough") : root.care.toClean.map(i => `${i.title}: ${root.care.size(i.size)} (${i.names.slice(0, 3).join(", ")}${i.count > 3 ? "..." : ""})`).join("\n")
                disabled: !root.care?.toClean?.length || root.care.cleaning
                onClicked: root.care.cleanNow()
            }

            NoteText {
                bad: true
                text: root.care?.cleanError ?? ""
            }
        }

        Group {
            title: Tr.tr("Clean up")

            NoteText {
                text: root.temp ? Tr.tr("Programs make these files again when they need them. Some take long to come back, such as downloaded packages. Close a program before you remove its files.") : root.st?.error ? "" : Tr.tr("Looking for temporary files...")
            }

            NoteText {
                bad: true
                text: root.st?.error ?? ""
            }

            Repeater {
                model: root.temp?.items ?? []

                ToggleRow {
                    id: file

                    required property var modelData
                    readonly property bool thumbnails: file.modelData.id === "thumbnails"

                    text: file.thumbnails ? Tr.tr("Thumbnails") : file.modelData.id
                    subtext: [root.size(file.modelData.size), file.thumbnails ? Tr.tr("Small previews of pictures and videos") : ""].filter(Boolean).join("  ·  ")
                    checked: root.chosen.includes(file.modelData.id)
                    onToggled: root.ticked = checked ? [...root.chosen, file.modelData.id] : root.chosen.filter(i => i !== file.modelData.id)
                }
            }

            ConfirmRow {
                id: remove

                visible: (root.temp?.items.length ?? 0) > 0
                action: root.st?.cleaning ? Tr.tr("Removing...") : Tr.tr("Remove the chosen temporary files")
                question: Tr.tr("Press again to remove them for good")
                subtext: Tr.tr("%1 chosen. Close the programs they belong to first").arg(root.size(root.sum))
                disabled: root.sum === 0 || Boolean(root.st?.cleaning)
                onConfirmed: {
                    root.st.clean(root.chosen);
                    root.ticked = [];
                }
            }

            ConfirmRow {
                visible: (root.temp?.bin ?? 0) > 0
                action: Tr.tr("Empty the bin")
                question: Tr.tr("Press again to delete what is in it for good")
                subtext: [root.size(root.st?.binTotal ?? 0), root.st?.binWhere].filter(Boolean).join("  ·  ")
                about: root.temp?.binToken
                disabled: !root.st?.binSeen
                onConfirmed: root.st.emptyBin(about)
            }

            RowButton {
                visible: (root.temp?.packages ?? 0) > 0
                icon: "update"
                text: Tr.tr("Old versions of installed packages")
                subtext: root.temp?.canClean ? Tr.tr("%1. It asks for your password; the last three versions stay").arg(root.size(root.temp.packages)) : Tr.tr("Cleaning them needs the package pacman-contrib")
                disabled: !root.temp?.canClean || Boolean(root.st?.cleaning)
                onClicked: root.st.cleanPackages()
            }

            RowButton {
                visible: (root.care?.logs ?? 0) > 200 * 1048576
                icon: "description"
                text: Tr.tr("Old logs of the system")
                subtext: Tr.tr("%1. The last four weeks stay; asks for your password").arg(root.care?.size(root.care.logs) ?? "")
                disabled: Boolean(root.care?.cleaning)
                onClicked: root.care.cleanLogs()
            }
        }
    }
}
