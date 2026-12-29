// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Hours, time per day and programs of somebody else (accounts.draft)
Column {
    id: root

    property var page: null
    readonly property var accounts: root.page.accounts
    readonly property var draft: root.accounts?.draft ?? null
    property string problem: ""

    function finished(said: var): void {
        if (said.ok)
            root.accounts.draft = null;
        else
            root.problem = root.page.tr(said.error);
    }

    function amount(minutes: var): string {
        return minutes === null ? root.page.tr("No limit") : minutes < 60 ? root.page.tr("%1 minutes").arg(minutes) : root.page.tr("%1 h").arg(minutes / 60);
    }

    width: parent?.width ?? 0

    Repeater {
        model: root.accounts?.draftRows ?? []

        ComboRow {
            id: rule

            required property var modelData
            readonly property string day: rule.modelData.part === "week" ? root.page.tr("Monday to Friday") : root.page.tr("Saturday and Sunday")

            page: root.page
            width: root.width
            title: rule.modelData.key === "from" ? root.page.tr("%1, from").arg(rule.day) : rule.modelData.key === "to" ? root.page.tr("%1, until").arg(rule.day) : root.page.tr("%1, time per day").arg(rule.day)
            choices: root.accounts.draftValues(rule.modelData.key).map(v => ({ text: rule.modelData.key === "minutes" ? root.amount(v) : root.accounts.hourText(v), value: v }))
            value: root.draft?.[rule.modelData.part][rule.modelData.key] ?? null
            onPicked: v => root.accounts.setDraft(rule.modelData.part, rule.modelData.key, v)
        }
    }
    SwitchRow {
        page: root.page
        width: root.width
        title: root.page.tr("Only the programs I choose")
        sub: root.page.tr("Others are hidden and do not start from the desktop. Somebody who knows commands can get round it")
        on: Array.isArray(root.draft?.programs)
        onMoved: v => root.accounts.chooseDraft(v, root.page.services.apps.entries)
    }
    ListView {
        width: root.width
        height: visible ? 240 : 0
        visible: Array.isArray(root.draft?.programs)
        clip: true
        model: visible ? root.accounts.programChoices(root.page.services.apps.entries) : []
        delegate: CheckRow {
            id: program

            required property var modelData
            readonly property string key: root.accounts.programId(program.modelData)

            page: root.page
            width: ListView.view.width
            title: program.modelData.name
            on: Boolean(root.draft?.programs?.includes(program.key))
            onClicked: root.accounts.draftProgram(program.key, !program.on)
        }
    }
    ErrorLabel {
        page: root.page
        width: root.width
        text: root.problem
    }
    InnerRow {
        page: root.page

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            PushButton {
                page: root.page
                enabled: root.page.can && root.accounts.special.can
                primary: true
                text: root.page.tr("Save")
                onClicked: root.accounts.saveDraft(root.finished)
            }
            PushButton {
                page: root.page
                visible: Boolean(root.accounts?.special.limits[root.draft?.name])
                enabled: root.page.can && root.accounts.special.can
                text: root.page.tr("Remove the limits")
                onClicked: root.accounts.noLimits(root.draft.name, root.finished)
            }
            PushButton {
                page: root.page
                text: root.page.tr("Cancel")
                onClicked: root.accounts.draft = null
            }
        }
    }
}
