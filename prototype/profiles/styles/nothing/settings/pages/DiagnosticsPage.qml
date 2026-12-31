// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// How the desktop does and what went wrong.
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var diag: root.services?.diagnostics ?? null
    property string opened: ""
    property int shown: 15
    property bool sure: false

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    Component.onCompleted: root.diag?.load()

    Group {
        kit: root.kit
        title: root.tr("Feedback")

        Line {
            kit: root.kit
            title: root.tr("Report a problem")
            sub: root.tr("Something does not work, looks wrong or is slow, or an idea")
            actions: [{ text: root.tr("Report"), off: !root.diag?.available, run: () => root.diag.ask() }]
        }
        Repeater {
            model: root.diag?.reports ?? []

            Column {
                id: report

                required property var modelData
                property string words: ""
                readonly property bool open: root.opened === report.modelData.id

                width: parent?.width ?? 0
                onOpenChanged: {
                    if (report.open && report.words === "")
                        root.diag.showOne(report.modelData.id, said => report.words = said.shown);
                }

                Line {
                    kit: root.kit
                    clickable: true
                    title: root.diag.reportTitle(report.modelData)
                    sub: root.diag.reportState(report.modelData)
                    actions: [
                        ...(root.diag?.canSend && report.modelData.state !== "sent" ? [{ text: root.tr("Send"), run: () => root.diag.send(report.modelData.id) }] : []),
                        { text: root.tr("Delete"), bad: true, run: () => root.diag.remove(report.modelData.id) }
                    ]
                    onClicked: root.opened = report.open ? "" : report.modelData.id
                }
                Words {
                    kit: root.kit
                    visible: report.open
                    text: report.open ? report.words : ""
                }
            }
        }
    }

    Group {
        kit: root.kit

        Toggle {
            kit: root.kit
            enabled: Boolean(root.diag?.available)
            title: root.diag?.aloneTitle ?? ""
            sub: root.diag?.aloneText ?? ""
            on: Boolean(root.diag?.sendsAlone)
            onMoved: v => root.diag.setSendsAlone(v)
        }
        Repeater {
            model: root.diag?.sentAlone ?? []

            Column {
                id: gone

                required property var modelData
                readonly property bool open: root.opened === gone.modelData.id

                width: parent?.width ?? 0

                Line {
                    kit: root.kit
                    clickable: true
                    title: root.tr("See what was sent")
                    sub: `${gone.modelData.id}  ·  ${root.diag.aloneState(gone.modelData)}`
                    onClicked: root.opened = gone.open ? "" : gone.modelData.id
                }
                Words {
                    kit: root.kit
                    visible: gone.open
                    text: gone.modelData.body
                }
            }
        }
    }

    Group {
        kit: root.kit

        Toggle {
            kit: root.kit
            enabled: Boolean(root.diag?.available)
            title: root.tr("Remember errors and performance")
            sub: root.diag?.available === false ? root.tr("The module diagnostics is not here.") : root.tr("For 30 days, on this computer")
            on: Boolean(root.diag?.on)
            onMoved: v => root.diag.setOn(v)
        }
        Choice {
            kit: root.kit
            title: root.tr("Desktop")
            sub: root.diag?.nowText ?? ""
            choices: [{ text: root.tr("Last day"), value: "day" }, { text: root.tr("Last week"), value: "week" }]
            value: root.diag?.span ?? null
            onPicked: v => root.diag.span = v
        }
        Matrix {
            title: root.tr("Memory")
            which: 0
        }
        Matrix {
            title: root.tr("CPU")
            which: 1
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Errors")

        Words {
            kit: root.kit
            text: root.diag?.errors.length === 0 ? root.tr("Nothing went wrong") : ""
        }
        Repeater {
            model: (root.diag?.errors ?? []).slice(0, root.shown)

            Column {
                id: error

                required property var modelData
                readonly property bool open: root.opened === error.modelData.id

                width: parent?.width ?? 0

                Line {
                    kit: root.kit
                    clickable: true
                    title: root.diag.title(error.modelData)
                    sub: root.diag.when(error.modelData.last)
                    value: root.diag.often(error.modelData)
                    onClicked: root.opened = error.open ? "" : error.modelData.id
                }
                Repeater {
                    model: error.open ? root.diag.details(error.modelData) : []

                    Words {
                        required property var modelData

                        kit: root.kit
                        text: `${modelData.title}: ${modelData.text}`
                    }
                }
            }
        }
        Line {
            kit: root.kit
            visible: (root.diag?.errors.length ?? 0) > root.shown
            actions: [{ text: root.tr("Show more"), run: () => root.shown += 40 }]
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Data")

        Line {
            kit: root.kit
            title: root.tr("Report")
            bad: Boolean(root.diag?.failed)
            sub: root.diag?.message || root.tr("A text file in Documents without anything personal, to add to a bug report yourself")
            actions: [
                { text: root.tr("Open"), off: !root.diag?.file, run: () => root.diag.showReport() },
                { text: root.tr("Make a report"), off: !root.diag?.available, run: () => root.diag.report() }
            ]
        }
        Line {
            kit: root.kit
            title: root.sure ? root.tr("Delete all errors and numbers?") : root.tr("Clear")
            sub: root.tr("All errors and numbers on this page")
            actions: root.sure ? [
                { text: root.tr("Cancel"), run: () => root.sure = false },
                {
                    text: root.tr("Clear"),
                    bad: true,
                    run: () => {
                        root.sure = false;
                        root.diag.clear();
                    }
                }
            ] : [{ text: root.tr("Clear"), off: !root.diag?.available, run: () => root.sure = true }]
        }
    }

    // Dots, a column for each stretch of time
    component Matrix: Item {
        id: matrix

        property string title: ""
        property int which: 0

        width: parent?.width ?? 0
        height: 104

        Words {
            kit: root.kit
            text: matrix.title
        }
        Words {
            kit: root.kit
            horizontalAlignment: Text.AlignRight
            font.family: root.kit?.monoFont ?? "Space Mono"
            text: root.diag?.reading(matrix.which, hover.hovered ? hover.point.position.x / dots.width : -1) ?? ""
        }
        Canvas {
            id: dots

            readonly property var values: root.diag?.values ?? []
            readonly property color lit: root.kit?.trackFill ?? "#f2f2f2"
            readonly property color dark: root.kit?.trackBg ?? "#262626"

            y: 34
            width: parent.width
            height: 60
            onValuesChanged: requestPaint()
            onLitChanged: requestPaint()
            onDarkChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d"), pitch = 7, dot = 4;
                ctx.clearRect(0, 0, width, height);
                const columns = Math.floor((width + pitch - dot) / pitch), rows = Math.floor((height + pitch - dot) / pitch), top = root.diag?.top(matrix.which) ?? 1;
                for (let c = 0; c < columns; c++) {
                    const value = dots.values[Math.floor(c * dots.values.length / columns)];
                    const high = value ? Math.max(1, Math.round(value[matrix.which] / top * rows)) : 0;
                    for (let r = 0; r < rows; r++) {
                        ctx.fillStyle = String(r < high ? dots.lit : dots.dark);
                        ctx.beginPath();
                        ctx.arc(c * pitch + dot / 2, height - r * pitch - dot / 2, dot / 2, 0, 2 * Math.PI);
                        ctx.fill();
                    }
                }
            }

            HoverHandler {
                id: hover
            }
        }
    }
}
