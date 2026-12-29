// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common

// Restore points of the system, the packages of before, and the Muda of before
PageBase {
    id: root

    readonly property var updates: SettingsKit.services?.updates ?? null

    title: Tr.tr("Restore points and ways back")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        NoteText {
            text: root.updates?.running ? `${root.updates.headline}. ${root.updates.sentence}` : root.updates?.waysText ?? ""
        }

        NoteText {
            bad: true
            text: root.updates?.error || (root.updates?.level === "failed" ? root.updates.sentence : "")
        }

        NoteText {
            text: root.updates?.run.kind === "back" && root.updates.run.state === "done" ? Tr.tr("Done. The old state is used from the next start on; restart now. The one of today stays as %1").arg(root.updates.run.kept || "-") : ""
        }

        ConfirmRow {
            visible: Boolean(root.updates?.ways.started)
            first: true
            last: true
            icon: "settings_backup_restore"
            action: Tr.tr("Keep the state you started")
            question: Tr.tr("Press again")
            subtext: Tr.tr("Restore point %1 runs now, only until the next start").arg(root.updates?.ways.started ?? "")
            onConfirmed: root.updates.goBack(root.updates.ways.started)
        }

        SectionHeader {
            text: Tr.tr("Restore points")
        }

        ToggleRow {
            visible: Boolean(root.updates?.hasPoints)
            first: true
            text: Tr.tr("One before each update")
            subtext: Tr.tr("If it cannot be made, the update does not start")
            checked: Boolean(root.updates?.settings.point)
            onToggled: root.updates.set("point", checked)
        }

        RowButton {
            visible: Boolean(root.updates?.ways.canPrepare)
            first: true
            icon: "add_circle"
            text: Tr.tr("Set up restore points")
            subtext: Tr.tr("With snapper: ten at most, the oldest go by themselves")
            disabled: Boolean(root.updates?.busy)
            onClicked: root.updates.prepare()
        }

        RowButton {
            visible: Boolean(root.updates?.hasPoints)
            icon: "add_circle"
            text: Tr.tr("Make one now")
            disabled: Boolean(root.updates?.busy)
            onClicked: root.updates.makePoint()
        }

        RowButton {
            first: !root.updates?.hasPoints
            last: true
            icon: "menu_open"
            text: root.updates?.ways.menu === "off" ? Tr.tr("Show them when the computer starts") : Tr.tr("When the computer starts")
            subtext: root.updates?.menuText ?? ""
            disabled: root.updates?.ways.menu !== "off" || root.updates.busy
            onClicked: root.updates.showInMenu()
        }

        SectionHeader {
            visible: Boolean(root.updates?.hasPoints)
            text: Tr.tr("Go back to")
        }

        Repeater {
            model: root.updates?.points ?? []

            ConfirmRow {
                required property var modelData
                required property int index

                first: index === 0
                icon: "history"
                iconLabel.color: Colours.palette.onSurfaceVariant
                action: modelData.text || Tr.tr("Restore point %1").arg(modelData.id)
                question: Tr.tr("Press again: the system as it was then, after a restart")
                subtext: modelData.date
                disabled: root.updates.busy
                onConfirmed: root.updates.goBack(modelData.id)
            }
        }

        RowButton {
            visible: Boolean(root.updates?.hasPoints)
            first: root.updates?.points.length === 0
            last: true
            icon: "refresh"
            text: Tr.tr("Look for restore points")
            subtext: root.updates?.ways.at > 0 ? Tr.tr("Seen: %1").arg(root.updates.timeText(root.updates.ways.at)) : Tr.tr("Asks for your password")
            disabled: Boolean(root.updates?.busy)
            onClicked: root.updates.findPoints()
        }

        SectionHeader {
            text: Tr.tr("Without a restore point")
        }

        ConfirmRow {
            first: true
            icon: "undo"
            action: Tr.tr("Undo the last update")
            question: Tr.tr("Press again: only the packages go back, your files stay")
            subtext: root.updates?.undoText ?? ""
            disabled: root.updates?.undo.count === 0 || root.updates?.undo.missing.length > 0 || Boolean(root.updates?.busy)
            onConfirmed: root.updates.undoLast()
        }

        ConfirmRow {
            last: true
            icon: "auto_awesome"
            action: Tr.tr("The Muda of before")
            question: Tr.tr("Press again: used after the next sign in")
            subtext: root.updates?.muda.previous?.length > 0 ? root.updates.muda.previous[0] : Tr.tr("There is none")
            disabled: !(root.updates?.muda.previous?.length > 0) || root.updates.busy
            onConfirmed: root.updates.mudaBack()
        }
    }
}
