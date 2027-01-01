// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import Caelestia.Scheme
import qs.modules.nexus
import qs.modules.nexus.common

// Something is wrong, the backup, cleaning
RowsPage {
    id: root

    readonly property var care: SettingsKit.services?.care ?? null

    readonly property real done: root.care?.progress.part ?? 0
    readonly property bool headed: SettingsKit.hasComponent("LevelRow")

    title: Tr.tr("Care")
    reads: root.care
    Component.onCompleted: root.care?.loadClean()

    NoteText {
        bad: true
        text: root.care?.available === false ? Tr.tr("The module care is not here.") : ""
    }

    LevelRow {
        readonly property int days: root.care?.days ?? -1

        visible: root.headed
        headline: root.care?.running ? `${Math.floor(root.done * 100)} %` : !root.care?.target ? Tr.tr("No backup") : days < 0 ? Tr.tr("Never") : days === 0 ? Tr.tr("Today") : days === 1 ? Tr.tr("1 day ago") : Tr.tr("%1 days ago").arg(days)
        detail: root.care?.sentence ?? ""
        bar: Boolean(root.care?.running)
        level: root.done
        bad: false
    }

    Group {
        first: !root.headed
        title: Tr.tr("Backup")

        NavRow {
            icon: ({ good: "cloud_done", running: "sync", bad: "sync_problem" })[root.care?.level] ?? "backup"
            iconLabel.color: root.care?.level === "good" ? Colours.palette.success : ["bad", "off"].includes(root.care?.level) ? Colours.palette.error : Colours.palette.onSurfaceVariant
            text: Tr.tr("Backup")
            subtext: root.headed ? "" : root.care?.sentence ?? ""
            onClicked: root.nState.openSubPage("care/BackupPage.qml")
        }

        RowButton {
            visible: ["good", "new", "bad"].includes(root.care?.level)
            icon: "play_arrow"
            text: Tr.tr("Back up now")
            onClicked: root.care.start()
        }
    }

    Group {
        title: Tr.tr("Something is wrong")

        Repeater {
            model: root.care?.areas ?? []

            NavRow {
                required property var modelData

                icon: modelData.icon
                text: modelData.title
                subtext: modelData.sub
                onClicked: {
                    root.care.look(modelData.id);
                    root.nState.openSubPage("care/RepairPage.qml");
                }
            }
        }
    }

    Group {
        title: Tr.tr("Clean up")

        NavRow {
            icon: "cleaning_services"
            text: Tr.tr("Storage")
            subtext: root.care?.rules.on ? Tr.tr("Cleans by itself. %1").arg(root.care.cleanText) : Tr.tr("What takes the space, and cleaning by itself")
            onClicked: root.nState.openSubPage("hardware/StoragePage.qml")
        }
    }
}
