// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

// How the backup is, when it runs, what it takes and leaves out
RowsPage {
    id: root

    readonly property var care: SettingsKit.services?.care ?? null
    readonly property bool set: Boolean(root.care?.target)

    title: Tr.tr("Backup")
    reads: root.care

    Lead {
        text: root.care?.sentence ?? ""
        bad: root.care?.level === "bad"
    }

    LevelBar {
        Layout.fillWidth: true
        visible: Boolean(root.care?.running)
        implicitHeight: 24
        level: root.care?.progress.part ?? 0
    }

    NoteText {
        bad: true
        text: root.care?.error ?? ""
    }

    Group {
        visible: Boolean(root.care?.doubt.length)
        first: true

        RowTable {
            table: [
                { icon: "check", text: Tr.tr("It was me, go on"), about: Tr.tr("The files went away on purpose"), run: () => root.care.wasMeAll() },
                { icon: "search", text: Tr.tr("Look again"), about: Tr.tr("Once the disk is connected"), off: () => Boolean(root.care?.running), run: () => root.care.start() }
            ]
        }
    }

    Group {
        first: true

        RowButton {
            visible: !root.set
            icon: "backup"
            text: Tr.tr("Set up a backup")
            subtext: Tr.tr("To another disk, a folder in the network or a server")
            disabled: !root.care?.backup.tool
            onClicked: root.nState.openSubPage("care/PlacePage.qml")
        }

        RowButton {
            visible: root.set
            icon: root.care?.running ? "stop" : "play_arrow"
            text: root.care?.running ? Tr.tr("Stop") : Tr.tr("Back up now")
            subtext: root.care?.running ? Tr.tr("The next run goes on where this one stopped") : ""
            onClicked: root.care.running ? root.care.stop() : root.care.start()
        }

        NavRow {
            visible: root.set
            icon: "settings_backup_restore"
            text: Tr.tr("Get files back")
            subtext: Tr.tr("Look into the copies, also for what was deleted")
            onClicked: {
                root.care.shown = null;
                root.care.browsing = "";
                root.nState.openSubPage("care/CopyPage.qml");
            }
        }
    }

    Group {
        visible: root.set
        title: Tr.tr("State")

        RowTable {
            table: [
                { text: Tr.tr("Last copy"), about: () => root.care?.lastText ?? "", value: "" },
                { text: Tr.tr("Place"), value: () => root.care?.where ?? "" },
                {
                    icon: "fact_check", text: Tr.tr("Try whether it can be read back"), about: () => root.care?.testText ?? "",
                    off: () => Boolean(root.care?.searching) || Boolean(root.care?.running), run: () => root.care.test()
                }
            ]
        }
    }

    Group {
        visible: root.set
        title: Tr.tr("Plan")

        RowTable {
            table: [
                {
                    icon: "cloud_backup", text: Tr.tr("Back up by itself"), about: Tr.tr("A missed time is made up for. On battery it waits"),
                    get: () => root.care?.plan.on, set: on => root.care.setPlan("on", on)
                },
                { icon: "schedule", text: Tr.tr("How often"), choices: () => root.care?.times ?? [], get: () => root.care?.plan.every, set: value => root.care.setPlan("every", value) },
                {
                    icon: "history", text: Tr.tr("Keep copies for"), about: Tr.tr("The older, the fewer: each hour, each day, each month, each year"),
                    choices: () => root.care?.keeps ?? [], get: () => root.care?.plan.keep, set: value => root.care.setPlan("keep", value)
                }
            ]
        }
    }

    Group {
        visible: root.set
        title: Tr.tr("What is copied")

        ToggleRow {
            icon.name: "home"
            text: Tr.tr("Everything in your home folder")
            subtext: Tr.tr("With the settings of programs. Without the bin and temporary files")
            checked: Boolean(root.care?.wholeHome)
            onToggled: root.care.setWhole(checked)
        }

        Repeater {
            model: root.set ? root.care.folders : []

            ToggleRow {
                required property var modelData

                icon.name: "folder"
                text: modelData.title
                subtext: modelData.title === modelData.path ? "" : modelData.path
                checked: modelData.on
                onToggled: root.care.setFolder(modelData.path, checked)
            }
        }

        TextFieldRow {
            id: more

            label: Tr.tr("Another folder")
            subtext: Tr.tr("Its path, then Enter")
            placeholderText: "/srv/photos"
            onAccepted: folder => {
                root.care.setFolder(folder, true);
                more.clear();
            }
        }
    }

    Group {
        visible: root.set
        title: Tr.tr("What is left out")

        Repeater {
            model: root.set ? root.care.skips : []

            ToggleRow {
                required property var modelData

                icon.name: "folder"
                text: modelData.title
                subtext: modelData.sub
                checked: modelData.on
                onToggled: root.care.setSkip(modelData.key, checked)
            }
        }

        Repeater {
            model: root.set ? root.care.plan.patterns : []

            InfoRow {
                id: left

                required property string modelData

                label: left.modelData
                actions: [{ text: Tr.tr("Remove"), run: () => root.care.removePattern(left.modelData) }]
            }
        }

        TextFieldRow {
            id: pattern

            label: Tr.tr("Other names")
            subtext: Tr.tr("A name, a path or *.tmp, then Enter")
            placeholderText: "*.tmp"
            onAccepted: names => {
                root.care.addPattern(names);
                pattern.clear();
            }
        }
    }

    Group {
        visible: root.set
        title: Tr.tr("Place")

        NavRow {
            icon: "swap_horiz"
            text: Tr.tr("Choose another place")
            subtext: Tr.tr("The copies at the old one stay there")
            onClicked: root.nState.openSubPage("care/PlacePage.qml")
        }

        ConfirmRow {
            action: Tr.tr("Stop using this backup")
            question: Tr.tr("Press again: the place and its password are forgotten here")
            subtext: Tr.tr("The copies are not deleted")
            disabled: Boolean(root.care?.running)
            onConfirmed: root.care.forget()
        }
    }
}
