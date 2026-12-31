// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

// Diagnostics & feedback: how the desktop does and what went wrong.
Page {
    id: root

    readonly property var diag: root.services?.diagnostics ?? null
    property int shown: 20

    Component.onCompleted: root.diag?.load()

    ButtonRow {
        page: root
        icon: "info"
        title: root.tr("Report a problem")
        sub: root.tr("Something does not work, looks wrong or is slow, or an idea")
        button: root.tr("Report")
        ready: Boolean(root.diag?.available)
        onPressed: root.diag.ask()
    }
    Repeater {
        model: root.diag?.reports ?? []

        Expander {
            id: report

            required property var modelData
            property string words: ""

            page: root
            icon: "history"
            title: root.diag.reportTitle(report.modelData)
            sub: root.diag.reportState(report.modelData)
            onOpenChanged: {
                if (report.open && report.words === "")
                    root.diag.showOne(report.modelData.id, said => report.words = said.shown);
            }

            Item {
                width: root.width
                height: reported.height + choices.height + 44

                Label {
                    id: reported

                    page: root
                    x: 58
                    y: 12
                    width: parent.width - x - 16
                    wrapMode: Text.WrapAnywhere
                    soft: true
                    text: report.words
                }
                Row {
                    id: choices

                    x: 58
                    anchors.top: reported.bottom
                    anchors.topMargin: 16
                    spacing: 8

                    PushButton {
                        page: root
                        visible: Boolean(root.diag?.canSend) && report.modelData.state !== "sent"
                        text: root.tr("Send")
                        onClicked: root.diag.send(report.modelData.id)
                    }
                    PushButton {
                        page: root
                        text: root.tr("Delete")
                        onClicked: root.diag.remove(report.modelData.id)
                    }
                }
            }
        }
    }

    SwitchRow {
        page: root
        enabled: Boolean(root.diag?.available)
        icon: "info"
        title: root.diag?.aloneTitle ?? ""
        on: Boolean(root.diag?.sendsAlone)
        onMoved: v => root.diag.setSendsAlone(v)
    }
    Label {
        page: root
        x: 58
        width: root.width - x - 16
        wrapMode: Text.Wrap
        soft: true
        text: root.diag?.aloneText ?? ""
    }
    Repeater {
        model: root.diag?.sentAlone ?? []

        Expander {
            id: gone

            required property var modelData

            page: root
            icon: "history"
            title: root.tr("See what was sent")
            sub: `${gone.modelData.id}  ·  ${root.diag.aloneState(gone.modelData)}`

            Item {
                width: root.width
                height: bytes.height + 28

                Label {
                    id: bytes

                    page: root
                    x: 58
                    y: 12
                    width: parent.width - x - 16
                    wrapMode: Text.WrapAnywhere
                    soft: true
                    text: gone.modelData.body
                }
            }
        }
    }

    SwitchRow {
        page: root
        enabled: Boolean(root.diag?.available)
        icon: "history"
        title: root.tr("Remember errors and performance")
        sub: root.diag?.available === false ? root.tr("The module diagnostics is not here.") : root.tr("For 30 days, on this computer")
        on: Boolean(root.diag?.on)
        onMoved: v => root.diag.setOn(v)
    }

    Heading {
        page: root
        text: root.tr("Performance")
    }
    ComboRow {
        page: root
        icon: "monitor"
        title: root.tr("Desktop")
        sub: root.diag?.nowText ?? ""
        choices: [{ text: root.tr("Last day"), value: "day" }, { text: root.tr("Last week"), value: "week" }]
        value: root.diag?.span
        onPicked: v => root.diag.span = v
    }
    Card {
        page: root

        Row {
            width: parent.width
            spacing: 24

            Graph {
                title: root.tr("Memory")
                which: 0
            }
            Graph {
                title: root.tr("CPU")
                which: 1
            }
        }
    }

    Heading {
        page: root
        text: root.tr("Errors")
    }
    Label {
        page: root
        visible: root.diag?.errors.length === 0
        soft: true
        text: root.tr("Nothing went wrong")
    }
    Repeater {
        model: (root.diag?.errors ?? []).slice(0, root.shown)

        Expander {
            id: error

            required property var modelData

            page: root
            icon: "error"
            title: root.diag.title(error.modelData)
            sub: root.diag.when(error.modelData.last)
            value: root.diag.often(error.modelData)

            Repeater {
                model: error.open ? root.diag.details(error.modelData) : []

                Item {
                    id: detail

                    required property var modelData

                    width: root.width
                    height: words.height + 20

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: root.kit?.dividerColor ?? "#323232"
                    }
                    Label {
                        page: root
                        x: 58
                        y: 10
                        width: 110
                        soft: true
                        text: detail.modelData.title
                    }
                    Label {
                        id: words

                        page: root
                        x: 176
                        y: 10
                        width: parent.width - x - 16
                        wrapMode: Text.Wrap
                        text: detail.modelData.text
                    }
                }
            }
        }
    }
    PushButton {
        page: root
        visible: (root.diag?.errors.length ?? 0) > root.shown
        text: root.tr("Show more")
        onClicked: root.shown += 40
    }

    Heading {
        page: root
        text: root.tr("Data")
    }
    ButtonRow {
        page: root
        icon: "folder"
        title: root.tr("Make a report")
        sub: root.tr("A text file in Documents without anything personal, to add to a bug report yourself")
        button: root.tr("Make a report")
        ready: Boolean(root.diag?.available)
        onPressed: root.diag.report()
    }
    ButtonRow {
        page: root
        visible: Boolean(root.diag?.file)
        icon: "folder"
        title: root.tr("Open the report")
        sub: root.diag?.file.split("/").pop() ?? ""
        button: root.tr("Open")
        onPressed: root.diag.showReport()
    }
    ButtonRow {
        page: root
        icon: "delete"
        title: root.tr("Delete diagnostic data")
        sub: root.tr("All errors and numbers on this page")
        button: root.tr("Clear")
        ready: Boolean(root.diag?.available)
        onPressed: sure.open()
    }
    ErrorLabel {
        page: root
        width: root.width
        text: root.diag?.failed ? root.diag.message : ""
    }
    Label {
        page: root
        width: root.width
        visible: text !== ""
        soft: true
        wrapMode: Text.Wrap
        text: root.diag?.failed ? "" : root.diag?.message ?? ""
    }

    Dialog {
        id: sure

        page: root
        title: root.tr("Delete diagnostic data?")
        accept: root.tr("Clear")
        onAccepted: root.diag.clear()

        Label {
            page: root
            width: parent.width
            wrapMode: Text.Wrap
            text: root.tr("The errors and numbers of the last 30 days are deleted. Reports you made stay.")
        }
    }

    component Graph: Item {
        id: graph

        property string title: ""
        property int which: 0

        width: (parent.width - 24) / 2
        height: 104

        Label {
            page: root
            text: graph.title
        }
        Label {
            page: root
            anchors.right: parent.right
            soft: true
            text: root.diag?.reading(graph.which, hover.hovered ? hover.point.position.x / plot.width : -1) ?? ""
        }
        Item {
            id: plot

            y: 32
            width: parent.width
            height: 72

            HoverHandler {
                id: hover
            }
            Rectangle {
                y: parent.height - 1
                width: parent.width
                height: 1
                color: root.kit?.dividerColor ?? "#323232"
            }
            Rectangle {
                visible: hover.hovered
                x: hover.point.position.x
                width: 1
                height: parent.height
                color: root.kit?.subfg ?? "#c5c5c5"
            }
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeWidth: 2
                    strokeColor: root.kit?.accent ?? "#4cc2ff"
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
