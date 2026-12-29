// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common

// Hours, time per day and programs of somebody else (accounts.draft)
PageBase {
    id: root

    readonly property var accounts: SettingsKit.services?.accounts ?? null
    readonly property var apps: SettingsKit.services?.apps ?? null
    readonly property var draft: root.accounts?.draft ?? null
    readonly property bool can: root.accounts?.state === "on" && !root.accounts.busy && root.accounts.special.can
    property string problem

    function finished(said: var): void {
        if (said.ok)
            root.nState.closeSubPage();
        else
            root.problem = Tr.tr(said.error);
    }

    function words(key: string, value: var): string {
        if (key !== "minutes")
            return root.accounts.hourText(value);
        return value === null ? Tr.tr("No limit") : value < 60 ? Tr.tr("%1 minutes").arg(value) : Tr.tr("%1 h").arg(value / 60);
    }

    title: Tr.tr("Time limits and programs")
    isSubPage: true
    Component.onDestruction: {
        if (root.accounts)
            root.accounts.draft = null;
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Repeater {
            model: root.accounts?.draftRows ?? []

            ColumnLayout {
                id: rule

                required property var modelData

                Layout.fillWidth: true
                spacing: 0

                Variants {
                    id: values

                    model: root.accounts.draftValues(rule.modelData.key).map(v => ({ value: v }))

                    MenuItem {
                        required property var modelData

                        text: root.words(rule.modelData.key, modelData.value)
                    }
                }

                SectionHeader {
                    visible: rule.modelData.key === "from"
                    first: rule.modelData.part === "week"
                    text: rule.modelData.part === "week" ? Tr.tr("Monday to Friday") : Tr.tr("Saturday and Sunday")
                }

                SelectRow {
                    first: rule.modelData.key === "from"
                    last: rule.modelData.key === "minutes"
                    label: rule.modelData.key === "from" ? Tr.tr("From") : rule.modelData.key === "to" ? Tr.tr("Until") : Tr.tr("Time per day")
                    menuItems: values.instances
                    active: values.instances.find(i => i.modelData.value === root.draft?.[rule.modelData.part][rule.modelData.key]) ?? null
                    onSelected: item => root.accounts.setDraft(rule.modelData.part, rule.modelData.key, item.modelData.value)
                }
            }
        }

        SectionHeader {
            text: Tr.tr("Programs")
        }

        ToggleRow {
            first: true
            last: !checked
            text: Tr.tr("Only the programs I choose")
            subtext: Tr.tr("Others are hidden. Somebody who knows commands can get round it")
            checked: Array.isArray(root.draft?.programs)
            onToggled: root.accounts.chooseDraft(checked, root.apps.entries)
        }

        Repeater {
            id: list

            model: Array.isArray(root.draft?.programs) ? root.accounts.programChoices(root.apps.entries).map(a => ({ id: root.accounts.programId(a), name: a.name })) : 0

            ToggleRow {
                id: program

                required property var modelData
                required property int index

                last: program.index === list.count - 1
                text: program.modelData.name
                checked: Boolean(root.draft?.programs?.includes(program.modelData.id))
                onToggled: root.accounts.draftProgram(program.modelData.id, checked)
            }
        }

        NoteText {
            bad: root.problem !== ""
            text: root.problem || Tr.tr(root.accounts?.special.why ?? "")
        }

        RowButton {
            visible: Boolean(root.accounts?.special.limits[root.draft?.name])
            first: true
            last: true
            icon: "timer_off"
            text: Tr.tr("Remove the limits")
            disabled: !root.can
            onClicked: root.accounts.noLimits(root.draft.name, root.finished)
        }

        FormButtons {
            Layout.topMargin: Tokens.spacing.medium
            nState: root.nState
            accept: Tr.trCtx("Save", "button")
            ready: root.can
            onAccepted: root.accounts.saveDraft(root.finished)
        }
    }
}
