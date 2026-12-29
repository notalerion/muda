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
    readonly property var temp: root.st?.temporary ?? null
    readonly property var words: ({
            apps: Tr.tr("Programs and system"), documents: Tr.tr("Documents"), pictures: Tr.tr("Pictures"), music: Tr.tr("Music"), videos: Tr.tr("Videos"),
            downloads: Tr.tr("Downloads"), desktop: Tr.tr("Desktop"), temporary: Tr.tr("Temporary files"), bin: Tr.tr("Bin"), other: Tr.tr("Other files of yours")
        })
    property var ticked: []
    property bool sure: false
    readonly property real sum: (root.temp?.items ?? []).filter(i => root.ticked.includes(i.id)).reduce((n, i) => n + i.size, 0)

    title: Tr.tr("Storage")
    isSubPage: true

    Component.onCompleted: {
        root.st?.measure();
        root.st?.look();
        root.care?.loadClean();
    }
    Component.onDestruction: root.st?.rest()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader {
            first: true
            text: Tr.tr("What takes the space")
        }

        InfoRow {
            first: true
            label: Tr.tr("Disk of your files")
            subtext: root.st?.measuring ? Tr.tr("Still measuring. A full disk takes a few minutes") : ""
            value: root.st?.total > 0 ? Tr.tr("%1 free of %2").arg(root.st.size(root.st.free)).arg(root.st.size(root.st.total)) : ""
        }

        Repeater {
            model: root.st?.parts ?? []

            InfoRow {
                required property var modelData
                required property int index

                last: index === root.st.parts.length - 1
                label: root.words[modelData.kind] ?? modelData.kind
                value: root.st.size(modelData.size)
            }
        }

        SectionHeader {
            text: Tr.tr("Clean by itself")
        }

        ToggleRow {
            first: true
            enabled: root.care?.available ?? false
            text: Tr.tr("Clean by itself")
            subtext: root.care?.cleanText ?? ""
            checked: Boolean(root.care?.rules.on)
            onToggled: root.care.setRule("on", checked)
        }

        ChoiceRow {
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
            text: Tr.tr("Old packages, once a week")
            subtext: Tr.tr("The last three versions stay. Asks for your password")
            checked: Boolean(root.care?.packagesAlone)
            onToggled: root.care.setPackagesAlone(checked)
        }

        RowButton {
            last: true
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

        SectionHeader {
            text: Tr.tr("Clean up")
        }

        InfoRow {
            visible: (root.st?.error ?? "") !== ""
            label: Tr.tr("Not everything could be removed")
            subtext: root.st?.error ?? ""
            value: ""
        }

        RowButton {
            first: true
            icon: "delete"
            text: root.st?.cleaning ? Tr.tr("Removing...") : root.sure ? Tr.tr("Press again to remove them for good") : Tr.tr("Remove the chosen temporary files")
            subtext: Tr.tr("%1 chosen. Close the programs they belong to first").arg(root.st?.size(root.sum) ?? "")
            disabled: root.sum === 0 || Boolean(root.st?.cleaning)
            onClicked: {
                if (!root.sure) {
                    root.sure = true;
                    return;
                }
                root.st.clean(root.ticked);
                root.ticked = [];
                root.sure = false;
            }
        }

        RowButton {
            visible: (root.temp?.packages ?? 0) > 0
            icon: "update"
            text: Tr.tr("Old versions of installed packages")
            subtext: root.temp?.canClean ? Tr.tr("%1. It asks for your password; the last three versions stay").arg(root.st.size(root.temp.packages)) : Tr.tr("Cleaning them needs the package pacman-contrib")
            disabled: !root.temp?.canClean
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

        ConfirmRow {
            visible: (root.temp?.bin ?? 0) > 0
            action: Tr.tr("Empty the bin")
            question: Tr.tr("Press again to delete what is in it for good")
            subtext: root.st?.size(root.temp?.binSize ?? 0) ?? ""
            disabled: Boolean(root.st?.cleaning)
            onConfirmed: root.st.emptyBin()
        }

        Repeater {
            model: root.temp?.items ?? []

            ToggleRow {
                required property var modelData
                required property int index

                last: index === root.temp.items.length - 1
                text: modelData.id
                subtext: root.st.size(modelData.size)
                checked: root.ticked.includes(modelData.id)
                onToggled: {
                    root.sure = false;
                    root.ticked = checked ? [...root.ticked, modelData.id] : root.ticked.filter(i => i !== modelData.id);
                }
            }
        }
    }
}
