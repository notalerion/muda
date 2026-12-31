// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

// How the desktop does and what went wrong
PageBase {
    id: root

    readonly property var diag: SettingsKit.services?.diagnostics ?? null
    readonly property var errors: (root.diag?.errors ?? []).slice(0, root.shown)
    readonly property var reports: root.diag?.reports ?? []
    property string opened: ""
    property int shown: 15

    title: Tr.tr("Diagnostics")
    isSubPage: true
    Component.onCompleted: root.diag?.load()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        RowButton {
            first: true
            last: root.reports.length === 0
            icon: "bug_report"
            text: Tr.tr("Report a problem")
            subtext: Tr.tr("Something does not work, looks wrong or is slow, or an idea")
            disabled: !root.diag?.available
            onClicked: root.diag.ask()
        }

        Repeater {
            model: root.reports

            ColumnLayout {
                id: report

                required property var modelData
                required property int index
                property string words: ""
                readonly property bool open: root.opened === report.modelData.id

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall / 2
                onOpenChanged: {
                    if (report.open && report.words === "")
                        root.diag.showOne(report.modelData.id, said => report.words = said.shown);
                }

                RowButton {
                    last: report.index === root.reports.length - 1 && !report.open
                    icon: report.modelData.state === "sent" ? "outgoing_mail" : "draft"
                    text: root.diag.reportTitle(report.modelData)
                    subtext: root.diag.reportState(report.modelData)
                    trailingIcon: report.open ? "expand_less" : "expand_more"
                    onClicked: root.opened = report.open ? "" : report.modelData.id
                }
                NoteText {
                    visible: report.open
                    text: report.words
                    textFormat: Text.PlainText
                }
                RowButton {
                    visible: report.open && Boolean(root.diag?.canSend) && report.modelData.state !== "sent"
                    icon: "send"
                    text: Tr.tr("Send")
                    onClicked: root.diag.send(report.modelData.id)
                }
                RowButton {
                    visible: report.open
                    last: true
                    icon: "delete"
                    text: Tr.tr("Delete")
                    onClicked: root.diag.remove(report.modelData.id)
                }
            }
        }

        SectionHeader {
            text: Tr.tr("Reports that go by themselves")
        }

        ToggleRow {
            first: true
            last: (root.diag?.sentAlone.length ?? 0) === 0
            enabled: Boolean(root.diag?.available)
            text: root.diag?.aloneTitle ?? ""
            checked: Boolean(root.diag?.sendsAlone)
            onToggled: root.diag.setSendsAlone(checked)
        }
        NoteText {
            text: root.diag?.aloneText ?? ""
        }

        Repeater {
            model: root.diag?.sentAlone ?? []

            ColumnLayout {
                id: gone

                required property var modelData
                required property int index
                readonly property bool open: root.opened === gone.modelData.id

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall / 2

                RowButton {
                    last: gone.index === root.diag.sentAlone.length - 1
                    icon: "outgoing_mail"
                    text: Tr.tr("See what was sent")
                    subtext: `${gone.modelData.id}  ·  ${root.diag.aloneState(gone.modelData)}`
                    trailingIcon: gone.open ? "expand_less" : "expand_more"
                    onClicked: root.opened = gone.open ? "" : gone.modelData.id
                }
                NoteText {
                    visible: gone.open
                    text: gone.modelData.body
                    textFormat: Text.PlainText
                }
            }
        }

        SectionHeader {
            text: Tr.tr("Errors and performance")
        }

        ToggleRow {
            first: true
            enabled: Boolean(root.diag?.available)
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

        Graph {
            label: Tr.tr("Memory")
            which: 0
        }

        Graph {
            last: true
            label: Tr.tr("CPU")
            which: 1
        }

        SectionHeader {
            text: Tr.tr("Errors")
        }

        NoteText {
            text: root.diag?.errors.length === 0 ? Tr.tr("Nothing went wrong") : ""
        }

        Repeater {
            model: root.errors

            ColumnLayout {
                id: error

                required property var modelData
                required property int index
                readonly property bool open: root.opened === error.modelData.id

                Layout.fillWidth: true
                spacing: 0

                RowButton {
                    first: error.index === 0
                    last: error.index === root.errors.length - 1
                    icon: "error"
                    text: root.diag.title(error.modelData)
                    subtext: `${root.diag.often(error.modelData)}  ·  ${root.diag.when(error.modelData.last)}`
                    trailingIcon: error.open ? "expand_less" : "expand_more"
                    onClicked: root.opened = error.open ? "" : error.modelData.id
                }

                Repeater {
                    model: error.open ? root.diag.details(error.modelData) : []

                    NoteText {
                        required property var modelData

                        text: `${modelData.title}: ${modelData.text}`
                        textFormat: Text.PlainText
                    }
                }
            }
        }

        RowButton {
            visible: (root.diag?.errors.length ?? 0) > root.shown
            first: true
            last: true
            icon: "expand_more"
            text: Tr.tr("Show more")
            onClicked: root.shown += 40
        }

        SectionHeader {
            text: Tr.tr("Data")
        }

        RowButton {
            first: true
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
            last: true
            action: Tr.tr("Clear")
            question: Tr.tr("Press again to clear it")
            subtext: Tr.tr("All errors and numbers on this page")
            disabled: !root.diag?.available
            onConfirmed: root.diag.clear()
        }

        NoteText {
            bad: Boolean(root.diag?.failed)
            text: root.diag?.message ?? ""
        }
    }

    component Graph: ConnectedRect {
        id: graph

        property string label
        property int which

        Layout.fillWidth: true
        implicitHeight: words.implicitHeight + 64 + Tokens.padding.medium * 3

        RowLayout {
            id: words

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padding.medium
            anchors.leftMargin: Tokens.padding.largeIncreased
            anchors.rightMargin: Tokens.padding.largeIncreased

            StyledText {
                Layout.fillWidth: true
                text: graph.label
                font: Tokens.font.body.small
            }

            StyledText {
                text: root.diag?.reading(graph.which, hover.hovered ? hover.point.position.x / plot.width : -1) ?? ""
                color: Colours.palette.onSurfaceVariant
                font: Tokens.font.body.small
            }
        }

        Item {
            id: plot

            anchors.left: words.left
            anchors.right: words.right
            anchors.top: words.bottom
            anchors.topMargin: Tokens.padding.medium
            height: 64

            HoverHandler {
                id: hover
            }

            Rectangle {
                visible: hover.hovered
                x: hover.point.position.x
                width: 1
                height: parent.height
                color: Colours.palette.outlineVariant
            }

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeWidth: 2
                    strokeColor: Colours.palette.primary
                    fillColor: "transparent"
                    joinStyle: ShapePath.RoundJoin
                    capStyle: ShapePath.RoundCap

                    PathMultiline {
                        paths: root.diag?.lines(graph.which, plot.width, plot.height) ?? []
                    }
                }
            }
        }
    }
}
