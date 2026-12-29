// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Hours, time per day and programs of somebody else (accounts.draft)
Column {
    id: root

    property var kit: null
    property var services: null
    readonly property var accounts: root.services?.accounts ?? null
    readonly property var draft: root.accounts?.draft ?? null
    readonly property bool can: root.accounts?.state === "on" && !root.accounts.busy && root.accounts.special.can
    property string problem: ""

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function finished(said: var): void {
        if (said.ok)
            root.accounts.draft = null;
        else
            root.problem = root.tr(said.error);
    }

    function amount(minutes: var): string {
        return minutes === null ? root.tr("No limit") : minutes < 60 ? root.tr("%1 minutes").arg(minutes) : root.tr("%1 h").arg(minutes / 60);
    }

    width: parent?.width ?? 0

    Repeater {
        model: root.accounts?.draftRows ?? []

        Choice {
            id: rule

            required property var modelData
            readonly property string day: rule.modelData.part === "week" ? root.tr("Monday to Friday") : root.tr("Saturday and Sunday")

            kit: root.kit
            title: rule.modelData.key === "from" ? root.tr("%1, from").arg(rule.day) : rule.modelData.key === "to" ? root.tr("%1, until").arg(rule.day) : root.tr("%1, time per day").arg(rule.day)
            choices: root.accounts.draftValues(rule.modelData.key).map(v => ({ text: rule.modelData.key === "minutes" ? root.amount(v) : root.accounts.hourText(v), value: v }))
            value: root.draft?.[rule.modelData.part][rule.modelData.key] ?? null
            onPicked: v => root.accounts.setDraft(rule.modelData.part, rule.modelData.key, v)
        }
    }
    Toggle {
        kit: root.kit
        title: root.tr("Only the programs I choose")
        sub: root.tr("Others are hidden and do not start from the desktop. Somebody who knows commands can get round it")
        on: Array.isArray(root.draft?.programs)
        onMoved: v => root.accounts.chooseDraft(v, root.services.apps.entries)
    }
    ListView {
        width: root.width
        height: visible ? 260 : 0
        visible: Array.isArray(root.draft?.programs)
        clip: true
        model: visible ? root.accounts.programChoices(root.services.apps.entries) : []
        delegate: Toggle {
            id: program

            required property var modelData
            readonly property string key: root.accounts.programId(program.modelData)

            width: ListView.view.width
            kit: root.kit
            title: program.modelData.name
            on: Boolean(root.draft?.programs?.includes(program.key))
            onMoved: v => root.accounts.draftProgram(program.key, v)
        }
    }
    Line {
        kit: root.kit
        title: root.problem || root.tr(root.accounts?.special.why ?? "")
        bad: root.problem !== ""
        actions: [
            { text: root.tr("Cancel"), run: () => root.accounts.draft = null },
            ...(root.accounts?.special.limits[root.draft?.name] ? [{ text: root.tr("Remove the limits"), off: !root.can, run: () => root.accounts.noLimits(root.draft.name, root.finished) }] : []),
            { text: root.tr("Save"), off: !root.can, run: () => root.accounts.saveDraft(root.finished) }
        ]
    }
}
