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

// Something is wrong, the backup, cleaning
PageBase {
    id: root

    readonly property var care: SettingsKit.services?.care ?? null

    title: Tr.tr("Care")
    Component.onCompleted: {
        root.care?.hold(true);
        root.care?.loadClean();
    }
    Component.onDestruction: root.care?.hold(false)

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        // `muda care versions PATH`: straight to that file, once the page stands (a new window loads it twice)
        Timer {
            interval: 300
            running: true
            onTriggered: {
                if (root.care?.takeWanted())
                    root.nState.openSubPage(5);
            }
        }

        NoteText {
            bad: true
            text: root.care?.available === false ? Tr.tr("The module care is not here.") : ""
        }

        SectionHeader {
            first: true
            text: Tr.tr("Backup")
        }

        NavRow {
            first: true
            last: !running.visible
            icon: ({ good: "cloud_done", running: "sync", bad: "sync_problem" })[root.care?.level] ?? "backup"
            iconLabel.color: root.care?.level === "good" ? Colours.palette.success : ["bad", "off"].includes(root.care?.level) ? Colours.palette.error : Colours.palette.onSurfaceVariant
            text: Tr.tr("Backup")
            subtext: root.care?.sentence ?? ""
            onClicked: root.nState.openSubPage(2)
        }

        RowButton {
            id: running

            visible: ["good", "new", "bad"].includes(root.care?.level)
            last: true
            icon: "play_arrow"
            text: Tr.tr("Back up now")
            onClicked: root.care.start()
        }

        SectionHeader {
            text: Tr.tr("Something is wrong")
        }

        Repeater {
            model: root.care?.areas ?? []

            NavRow {
                required property var modelData
                required property int index

                first: index === 0
                last: index === root.care.areas.length - 1
                icon: modelData.icon
                text: modelData.title
                subtext: modelData.sub
                onClicked: {
                    root.care.look(modelData.id);
                    root.nState.openSubPage(1);
                }
            }
        }

        SectionHeader {
            text: Tr.tr("Clean up")
        }

        NavRow {
            first: true
            last: true
            icon: "cleaning_services"
            text: Tr.tr("Storage")
            subtext: root.care?.rules.on ? Tr.tr("Cleans by itself. %1").arg(root.care.cleanText) : Tr.tr("What takes the space, and cleaning by itself")
            onClicked: root.nState.openSubPage(6)
        }
    }
}
