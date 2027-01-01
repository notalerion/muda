// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

// How the backup is, when it runs, what it takes and leaves out
PageBase {
    id: root

    readonly property var care: SettingsKit.services?.care ?? null
    readonly property bool set: Boolean(root.care?.target)

    title: Tr.tr("Backup")
    isSubPage: true
    Component.onCompleted: root.care?.hold(true)
    Component.onDestruction: root.care?.hold(false)

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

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

            RowButton {
                icon: "check"
                text: Tr.tr("It was me, go on")
                subtext: Tr.tr("The files went away on purpose")
                onClicked: root.care.wasMeAll()
            }

            RowButton {
                icon: "search"
                text: Tr.tr("Look again")
                subtext: Tr.tr("Once the disk is connected")
                disabled: Boolean(root.care?.running)
                onClicked: root.care.start()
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
                    root.nState.openSubPage("care/CopyPage.qml");
                }
            }
        }

        Group {
            visible: root.set
            title: Tr.tr("State")

            InfoRow {
                label: Tr.tr("Last copy")
                subtext: root.care?.lastText ?? ""
            }

            InfoRow {
                label: Tr.tr("Place")
                value: root.care?.where ?? ""
            }

            RowButton {
                icon: "fact_check"
                text: Tr.tr("Try whether it can be read back")
                subtext: root.care?.testText ?? ""
                disabled: Boolean(root.care?.searching) || Boolean(root.care?.running)
                onClicked: root.care.test()
            }
        }

        Group {
            visible: root.set
            title: Tr.tr("Plan")

            ToggleRow {
                icon.name: "cloud_backup"
                text: Tr.tr("Back up by itself")
                subtext: Tr.tr("A missed time is made up for. On battery it waits")
                checked: Boolean(root.care?.plan.on)
                onToggled: root.care.setPlan("on", checked)
            }

            ChoiceRow {
                icon: "schedule"
                label: Tr.tr("How often")
                choices: root.care?.times ?? []
                value: root.care?.plan.every
                onPicked: value => root.care.setPlan("every", value)
            }

            ChoiceRow {
                icon: "history"
                label: Tr.tr("Keep copies for")
                subtext: Tr.tr("The older, the fewer: each hour, each day, each month, each year")
                choices: root.care?.keeps ?? []
                value: root.care?.plan.keep
                onPicked: value => root.care.setPlan("keep", value)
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
}
