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
