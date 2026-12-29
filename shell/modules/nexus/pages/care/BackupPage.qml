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

        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            Layout.bottomMargin: Tokens.spacing.medium
            text: root.care?.sentence ?? ""
            color: root.care?.level === "bad" ? Colours.palette.error : Colours.palette.onSurface
            font: Tokens.font.title.medium
            wrapMode: Text.WordWrap
        }

        NoteText {
            bad: true
            text: root.care?.error ?? ""
        }

        RowButton {
            visible: !root.set
            first: true
            last: true
            icon: "backup"
            text: Tr.tr("Set up a backup")
            subtext: Tr.tr("To another disk, a folder in the network or a server")
            disabled: !root.care?.backup.tool
            onClicked: root.nState.openSubPage(3)
        }

        RowButton {
            visible: root.set
            first: true
            icon: root.care?.running ? "stop" : "play_arrow"
            text: root.care?.running ? Tr.tr("Stop") : Tr.tr("Back up now")
            subtext: root.care?.running ? Tr.tr("The next run goes on where this one stopped") : ""
            onClicked: root.care.running ? root.care.stop() : root.care.start()
        }

        NavRow {
            visible: root.set
            last: true
            icon: "settings_backup_restore"
            text: Tr.tr("Get files back")
            subtext: Tr.tr("Look into the copies, also for what was deleted")
            onClicked: {
                root.care.shown = null;
                root.nState.openSubPage(4);
            }
        }

        SectionHeader {
            visible: root.set
            text: Tr.tr("State")
        }

        InfoRow {
            visible: root.set
            first: true
            label: Tr.tr("Last copy")
            subtext: root.care?.lastText ?? ""
            value: ""
        }

        InfoRow {
            visible: root.set
            label: Tr.tr("Place")
            value: root.care?.where ?? ""
        }

        RowButton {
            visible: root.set
            last: true
            icon: "fact_check"
            text: Tr.tr("Try whether it can be read back")
            subtext: root.care?.testText ?? ""
            disabled: Boolean(root.care?.searching) || Boolean(root.care?.running)
            onClicked: root.care.test()
        }

        SectionHeader {
            visible: root.set
            text: Tr.tr("Plan")
        }

        ToggleRow {
            visible: root.set
            first: true
            text: Tr.tr("Back up by itself")
            subtext: Tr.tr("A missed time is made up for. On battery it waits")
            checked: Boolean(root.care?.plan.on)
            onToggled: root.care.setPlan("on", checked)
        }

        ChoiceRow {
            visible: root.set
            label: Tr.tr("How often")
            choices: root.care?.times ?? []
            value: root.care?.plan.every
            onPicked: value => root.care.setPlan("every", value)
        }

        ChoiceRow {
            visible: root.set
            last: true
            label: Tr.tr("Keep copies for")
            subtext: Tr.tr("The older, the fewer: each hour, each day, each month, each year")
            choices: root.care?.keeps ?? []
            value: root.care?.plan.keep
            onPicked: value => root.care.setPlan("keep", value)
        }

        SectionHeader {
            visible: root.set
            text: Tr.tr("What is copied")
        }

        ToggleRow {
            visible: root.set
            first: true
            text: Tr.tr("Everything in your home folder")
            subtext: Tr.tr("With the settings of programs. Without the bin and temporary files")
            checked: Boolean(root.care?.wholeHome)
            onToggled: root.care.setWhole(checked)
        }

        Repeater {
            model: root.set ? root.care.folders : []

            ToggleRow {
                required property var modelData

                text: modelData.title
                subtext: modelData.title === modelData.path ? "" : modelData.path
                checked: modelData.on
                onToggled: root.care.setFolder(modelData.path, checked)
            }
        }

        TextFieldRow {
            id: more

            visible: root.set
            last: true
            label: Tr.tr("Another folder")
            subtext: Tr.tr("Its path, then Enter")
            placeholderText: "/srv/photos"
            field.onAccepted: {
                root.care.setFolder(field.text, true);
                more.clear();
            }
        }

        SectionHeader {
            visible: root.set
            text: Tr.tr("What is left out")
        }

        Repeater {
            model: root.set ? root.care.skips : []

            ToggleRow {
                required property var modelData
                required property int index

                first: index === 0
                text: modelData.title
                subtext: modelData.sub
                checked: modelData.on
                onToggled: root.care.setSkip(modelData.key, checked)
            }
        }

        Repeater {
            model: root.set ? root.care.plan.patterns : []

            RowButton {
                required property string modelData

                icon: "close"
                text: modelData
                subtext: Tr.tr("Press to copy it again")
                onClicked: root.care.removePattern(modelData)
            }
        }

        TextFieldRow {
            id: pattern

            visible: root.set
            last: true
            label: Tr.tr("Other names")
            subtext: Tr.tr("A name, a path or *.tmp, then Enter")
            placeholderText: "*.tmp"
            field.onAccepted: {
                root.care.addPattern(field.text);
                pattern.clear();
            }
        }

        SectionHeader {
            visible: root.set
            text: Tr.tr("Place")
        }

        NavRow {
            visible: root.set
            first: true
            icon: "swap_horiz"
            text: Tr.tr("Choose another place")
            subtext: Tr.tr("The copies at the old one stay there")
            onClicked: root.nState.openSubPage(3)
        }

        ConfirmRow {
            visible: root.set
            last: true
            action: Tr.tr("Stop using this backup")
            question: Tr.tr("Press again: the place and its password are forgotten here")
            subtext: Tr.tr("The copies are not deleted")
            disabled: Boolean(root.care?.running)
            onConfirmed: root.care.forget()
        }
    }
}
