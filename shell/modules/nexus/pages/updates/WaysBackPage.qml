// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common

// Restore points of the system, the older packages, and the previous version of Muda
RowsPage {
    id: root

    readonly property var updates: SettingsKit.services?.updates ?? null
    readonly property bool busy: Boolean(root.updates?.busy)
    readonly property bool hasPoints: Boolean(root.updates?.hasPoints)

    title: Tr.tr("Restore points and ways back")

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

    RowButton {
        visible: root.updates?.run.kind === "back" && root.updates.run.state === "done"
        first: true
        last: true
        icon: "restart_alt"
        text: Tr.tr("Restart now")
        onClicked: root.updates.restartNow()
    }

    Group {
        visible: Boolean(root.updates?.ways.started)

        ConfirmRow {
            icon: "settings_backup_restore"
            action: Tr.tr("Keep the state you started")
            question: Tr.tr("Press again")
            subtext: Tr.tr("Restore point %1 runs now, only until the next start").arg(root.updates?.ways.started ?? "")
            disabled: root.busy
            onConfirmed: root.updates.goBack(root.updates.ways.started)
        }
    }

    Group {
        title: Tr.tr("Restore points")

        RowTable {
            table: [
                {
                    icon: "history", text: Tr.tr("One before each update"), about: Tr.tr("If it cannot be made, the update does not start"),
                    shown: () => root.hasPoints, get: () => root.updates?.settings.point, set: on => root.updates.set("point", on)
                },
                {
                    icon: "add_circle", text: Tr.tr("Set up restore points"), about: Tr.tr("With snapper: ten at most, the oldest go by themselves"),
                    shown: () => Boolean(root.updates?.ways.canPrepare), off: () => root.busy, run: () => root.updates.prepare()
                },
                { icon: "add_circle", text: Tr.tr("Make one now"), shown: () => root.hasPoints, off: () => root.busy, run: () => root.updates.makePoint() },
                {
                    icon: "power", text: Tr.tr("When the computer starts"), about: () => root.updates?.menuText ?? "",
                    value: "", actions: () => root.updates?.ways.menu === "off" ? [{ text: Tr.tr("Turn on"), off: root.busy, run: () => root.updates.showInMenu() }] : []
                }
            ]
        }
    }

    Group {
        visible: root.hasPoints
        title: Tr.tr("Go back to")

        NoteText {
            text: Tr.tr("Your password goes back too, that of the disk stays")
        }

        Repeater {
            model: root.updates?.points ?? []

            ConfirmRow {
                required property var modelData

                icon: "history"
                iconLabel.color: Colours.palette.onSurfaceVariant
                action: modelData.text || Tr.tr("Restore point %1").arg(modelData.id)
                question: Tr.tr("Press again: the system as it was then, after a restart")
                subtext: modelData.date
                disabled: root.busy
                onConfirmed: root.updates.goBack(modelData.id)
            }
        }

        RowButton {
            icon: "refresh"
            text: Tr.tr("Look for restore points")
            subtext: root.updates?.ways.at > 0 ? Tr.tr("Seen: %1").arg(root.updates.timeText(root.updates.ways.at)) : Tr.tr("Asks for your password")
            disabled: root.busy
            onClicked: root.updates.findPoints()
        }
    }

    Group {
        title: Tr.tr("Without a restore point")

        ConfirmRow {
            icon: "undo"
            action: Tr.tr("Undo the last update")
            question: Tr.tr("Press again: only the packages go back, your files stay")
            subtext: root.updates?.undoText ?? ""
            disabled: !(root.updates?.undo.count > 0) || root.updates.undo.missing.length > 0 || root.busy
            about: root.updates?.undo.at
            onConfirmed: root.updates.undoLast(about)
        }

        ConfirmRow {
            icon: "auto_awesome"
            action: Tr.tr("Previous version of Muda")
            question: Tr.tr("Press again: used after the next sign in")
            subtext: root.updates?.muda.previous?.length > 0 ? root.updates.muda.previous[0] : Tr.tr("None is kept on this computer")
            disabled: !(root.updates?.muda.previous?.length > 0) || root.busy
            about: root.updates?.muda.previous?.[0]
            onConfirmed: root.updates.mudaBack(about)
        }
    }
}
