// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

// How the desktop does and what went wrong
PageBase {
    id: root

    readonly property var diag: SettingsKit.services?.diagnostics ?? null
    property string opened: ""
    property int shown: 15

    function turn(id: string): void {
        root.opened = root.opened === id ? "" : id;
    }

    title: Tr.tr("Diagnostics")
    isSubPage: true
    Component.onCompleted: root.diag?.load()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true

            RowButton {
                icon: "bug_report"
                text: Tr.tr("Report a problem")
                subtext: Tr.tr("Something does not work, looks wrong or is slow, or an idea")
                disabled: !root.diag?.available
                onClicked: root.diag.ask()
            }

            Repeater {
                model: root.diag?.reports ?? []

                FoldRow {
                    id: report

                    required property var modelData
                    readonly property bool sent: report.modelData.state === "sent"
                    property string words: ""

                    icon: report.sent ? "outgoing_mail" : "draft"
                    text: root.diag.reportTitle(report.modelData)
                    subtext: root.diag.reportState(report.modelData)
                    open: root.opened === report.modelData.id
                    actions: [
                        ...(root.diag?.canSend && !report.sent ? [{ icon: "send", text: Tr.tr("Send"), run: () => root.diag.send(report.modelData.id) }] : []),
                        { icon: "delete", text: Tr.tr("Delete"), bad: true, run: () => root.diag.remove(report.modelData.id) }
                    ]
                    onClicked: root.turn(report.modelData.id)
                    onOpenChanged: {
                        if (report.open && report.words === "")
                            root.diag.showOne(report.modelData.id, said => report.words = said.shown);
                    }

                    NoteText {
                        text: report.words
                        textFormat: Text.PlainText
                    }
                }
            }
        }

        Group {
            title: Tr.tr("Reports that go by themselves")

            ToggleRow {
                enabled: Boolean(root.diag?.available)
                icon.name: "error"
                text: root.diag?.aloneTitle ?? ""
                checked: Boolean(root.diag?.sendsAlone)
                onToggled: root.diag.setSendsAlone(checked)
            }

            NoteText {
                text: root.diag?.aloneText ?? ""
            }

            Repeater {
                model: root.diag?.sentAlone ?? []

                FoldRow {
                    id: gone

                    required property var modelData

                    icon: "outgoing_mail"
                    text: Tr.tr("See what was sent")
                    subtext: `${gone.modelData.id}  ·  ${root.diag.aloneState(gone.modelData)}`
                    open: root.opened === gone.modelData.id
                    onClicked: root.turn(gone.modelData.id)

                    NoteText {
                        text: gone.modelData.body
                        textFormat: Text.PlainText
                    }
                }
            }
        }

        Group {
            title: Tr.tr("Errors and performance")

            ToggleRow {
                enabled: Boolean(root.diag?.available)
                icon.name: "history"
                text: Tr.tr("Remember errors and performance")
                subtext: root.diag?.available === false ? Tr.tr("The module diagnostics is not here.") : Tr.tr("For 30 days, on this computer")
                checked: Boolean(root.diag?.on)
                onToggled: root.diag.setOn(checked)
            }

            ChoiceRow {
                label: Tr.tr("Desktop")
                subtext: root.diag?.nowText ?? ""
                choices: [{ text: Tr.tr("Last day"), value: "day" }, { text: Tr.tr("Last week"), value: "week" }]
                value: root.diag?.span ?? null
                onPicked: value => root.diag.span = value
            }

            GraphRow {
                label: Tr.tr("Memory")
                source: root.diag
                which: 0
            }

            GraphRow {
                label: Tr.tr("CPU")
                source: root.diag
                which: 1
            }
        }

        Group {
            title: Tr.tr("Errors")

            NoteText {
                text: root.diag?.errors.length === 0 ? Tr.tr("Nothing went wrong") : ""
            }

            Repeater {
                model: (root.diag?.errors ?? []).slice(0, root.shown)

                FoldRow {
                    id: error

                    required property var modelData

                    icon: "error"
                    text: root.diag.title(error.modelData)
                    subtext: root.diag.when(error.modelData.last)
                    value: root.diag.often(error.modelData)
                    open: root.opened === error.modelData.id
                    onClicked: root.turn(error.modelData.id)

                    NoteText {
                        text: root.diag.details(error.modelData).map(d => `${d.title}: ${d.text}`).join("\n")
                        textFormat: Text.PlainText
                    }
                }
            }

            RowButton {
                visible: (root.diag?.errors.length ?? 0) > root.shown
                icon: "expand_more"
                text: Tr.tr("Show more")
                onClicked: root.shown += 40
            }
        }

        Group {
            title: Tr.tr("Data")

            RowButton {
                icon: "description"
                text: Tr.tr("Make a report")
                subtext: Tr.tr("A text file in Documents without anything personal, to add to a bug report yourself")
                disabled: !root.diag?.available
                onClicked: root.diag.report()
            }

            RowButton {
                visible: Boolean(root.diag?.file)
                icon: "folder_open"
                text: Tr.tr("Open the report")
                subtext: root.diag?.file.split("/").pop() ?? ""
                onClicked: root.diag.showReport()
            }

            ConfirmRow {
                action: Tr.tr("Clear")
                question: Tr.tr("Press again to clear it")
                subtext: Tr.tr("The errors and numbers of the last 30 days are deleted. Reports you made stay.")
                disabled: !root.diag?.available
                onConfirmed: root.diag.clear()
            }

            NoteText {
                bad: Boolean(root.diag?.failed)
                text: root.diag?.message ?? ""
            }
        }
    }
}
