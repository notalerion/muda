// SPDX-License-Identifier: GPL-3.0-or-later
// Curves of y = f(x): the wheel zooms where the pointer is, dragging moves
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"
import "graph.js" as Curves

FocusScope {
    id: root

    property var ui: null
    property var lines: ["x^2"]
    property real middleX: 0
    property real middleY: 0
    property real perPixel: 0.04        // how much of x and y one pixel is
    readonly property var functions: lines.map(l => Curves.compile(l))
    readonly property var inks: ui.dark ? ["#4cc2ff", "#ff99a4", "#6ccb5f", "#fce100", "#c39bff"] : ["#0067c0", "#c42b1c", "#0f7b0f", "#9d5d00", "#744da9"]
    readonly property bool wide: width >= 560

    function zoom(by: real, x: real, y: real): void {
        const next = Math.max(1e-7, Math.min(1e5, root.perPixel * by));
        root.middleX += (x - paper.width / 2) * (root.perPixel - next);
        root.middleY -= (y - paper.height / 2) * (root.perPixel - next);
        root.perPixel = next;
    }

    function write(index: int, text: string): void {
        const next = root.lines.slice();
        next[index] = text;
        root.lines = next;
    }

    onFunctionsChanged: paper.requestPaint()
    onMiddleXChanged: paper.requestPaint()
    onMiddleYChanged: paper.requestPaint()
    onPerPixelChanged: paper.requestPaint()

    Rectangle {
        id: sheet

        x: 4
        width: root.wide ? parent.width - 288 : parent.width - 8
        height: root.wide ? parent.height - 4 : parent.height - panel.height - 8
        radius: 4
        color: root.ui.look.shade("content", "#1c1c1c", "#ffffff")
        border.color: root.ui.stroke

        Canvas {
            id: paper

            readonly property color ink: root.ui.text
            readonly property color rule: root.ui.look.shade("line", "#333333", "#e5e5e5")

            anchors.fill: parent
            anchors.margins: 1
            onInkChanged: requestPaint()
            onRuleChanged: requestPaint()
            onPaint: {
                const c = getContext("2d"), w = width, h = height, k = root.perPixel;
                const px = x => w / 2 + (x - root.middleX) / k, py = y => h / 2 - (y - root.middleY) / k;
                const at = x => root.middleX + (x - w / 2) * k;
                c.reset();
                c.font = `11px "${root.ui.font}"`;
                const step = Curves.step(k, 60), digits = Math.max(0, -Math.floor(Math.log10(step) + 1e-9));
                const label = v => (Math.abs(v) >= 1e6 || step < 1e-5 ? v.toExponential(2) : v.toFixed(digits)).replace(".", Qt.locale().decimalPoint);
                const grid = String(paper.rule), dim = String(root.ui.dim), ink = String(root.ui.text);
                const axisX = Math.max(0, Math.min(w - 1, px(0))), axisY = Math.max(0, Math.min(h - 1, py(0)));
                c.lineWidth = 1;
                const stroke = (colour, x1, y1, x2, y2) => {
                    c.strokeStyle = colour;
                    c.beginPath();
                    c.moveTo(Math.round(x1) + 0.5, Math.round(y1) + 0.5);
                    c.lineTo(Math.round(x2) + 0.5, Math.round(y2) + 0.5);
                    c.stroke();
                };
                const firstX = Math.ceil(at(0) / step), firstY = Math.ceil((root.middleY - h / 2 * k) / step);
                for (let n = firstX; px(n * step) < w; n++)
                    stroke(grid, px(n * step), 0, px(n * step), h);
                for (let n = firstY; py(n * step) > 0; n++)
                    stroke(grid, 0, py(n * step), w, py(n * step));
                stroke(dim, axisX, 0, axisX, h);
                stroke(dim, 0, axisY, w, axisY);

                root.functions.forEach((f, i) => {
                    if (!f)
                        return;
                    c.strokeStyle = root.inks[i % root.inks.length];
                    c.lineWidth = 2;
                    c.lineJoin = "round";
                    c.beginPath();
                    let on = false, before = 0;
                    for (let x = 0; x <= w; x++) {
                        const v = f(at(x));
                        if (!isFinite(v)) {
                            on = false;
                            continue;
                        }
                        const y = Math.max(-h, Math.min(2 * h, py(v)));
                        if (on && !Curves.jumps(f, before, at(x), 20 * k))
                            c.lineTo(x, y);
                        else
                            c.moveTo(x, y);
                        on = true;
                        before = at(x);
                    }
                    c.stroke();
                });

                c.fillStyle = ink;
                c.textAlign = "center";
                for (let n = firstX; px(n * step) < w; n++) {
                    if (n)
                        c.fillText(label(n * step), px(n * step), axisY > h - 18 ? axisY - 5 : axisY + 13);
                }
                c.textAlign = axisX < 40 ? "left" : "right";
                for (let n = firstY; py(n * step) > 0; n++) {
                    if (n)
                        c.fillText(label(n * step), axisX < 40 ? axisX + 5 : axisX - 5, py(n * step) + 4);
                }
            }
        }

        DragHandler {
            property point last

            target: null
            onActiveChanged: last = Qt.point(0, 0)
            onActiveTranslationChanged: {
                if (!active)
                    return;
                root.middleX -= (activeTranslation.x - last.x) * root.perPixel;
                root.middleY += (activeTranslation.y - last.y) * root.perPixel;
                last = Qt.point(activeTranslation.x, activeTranslation.y);
            }
        }

        WheelHandler {
            onWheel: event => root.zoom(Math.pow(0.8, event.angleDelta.y / 120), event.x, event.y)
        }

        Column {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 6

            IconButton {
                ui: root.ui
                color: root.ui.menu
                iconName: "zoom-in"
                onClicked: root.zoom(0.8, paper.width / 2, paper.height / 2)
            }

            IconButton {
                ui: root.ui
                color: root.ui.menu
                iconName: "zoom-out"
                onClicked: root.zoom(1.25, paper.width / 2, paper.height / 2)
            }

            IconButton {
                ui: root.ui
                color: root.ui.menu
                iconName: "fit"
                onClicked: {
                    root.middleX = 0;
                    root.middleY = 0;
                    root.perPixel = 0.04;
                }
            }
        }
    }

    // --- The functions: Enter adds the next one ---
    Column {
        id: panel

        x: root.wide ? parent.width - 280 : 4
        y: root.wide ? 0 : parent.height - height - 4
        width: root.wide ? 276 : parent.width - 8
        spacing: 4

        Repeater {
            id: fields

            model: root.lines.length

            Rectangle {
                id: row

                required property int index
                readonly property alias input: input
                readonly property bool wrong: input.text.trim() !== "" && !root.functions[index]

                width: panel.width
                height: 40
                radius: 4
                color: root.ui.control
                border.color: wrong ? root.ui.look.bad : input.activeFocus ? root.inks[index % root.inks.length] : root.ui.stroke

                Rectangle {
                    width: 40
                    height: parent.height
                    radius: 4
                    color: root.inks[row.index % root.inks.length]

                    Text {
                        anchors.centerIn: parent
                        color: root.ui.dark ? "#000000" : "#ffffff"
                        font.family: "Noto Serif"
                        font.italic: true
                        font.pixelSize: 16
                        text: "f"
                    }
                }

                Words {
                    id: head

                    x: 50
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    size: 14
                    color: root.ui.dim
                    text: "y ="
                }

                TextInput {
                    id: input

                    x: head.x + head.implicitWidth + 6
                    width: cross.x - x - 4
                    height: parent.height
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    focus: row.index === 0
                    color: root.ui.text
                    selectionColor: root.ui.accentColor
                    selectByMouse: true
                    font.family: root.ui.font
                    font.pixelSize: 16
                    maximumLength: 200
                    Component.onCompleted: text = root.lines[row.index]
                    onTextEdited: root.write(row.index, text)
                    onAccepted: {
                        if (row.index + 1 === root.lines.length && root.lines.length < root.inks.length && text.trim())
                            root.lines = root.lines.concat([""]);
                        fields.itemAt(row.index + 1)?.input.forceActiveFocus();
                    }

                    HoverHandler {
                        cursorShape: Qt.IBeamCursor
                    }
                }

                IconButton {
                    id: cross

                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    y: 4
                    width: 32
                    ui: root.ui
                    iconSize: 10
                    iconName: "dismiss"
                    onClicked: {
                        const left = root.lines.filter((l, i) => i !== row.index);
                        root.lines = left.length ? left : [""];
                        for (let i = 0; i < fields.count; i++)
                            fields.itemAt(i).input.text = root.lines[i];
                    }
                }
            }
        }
    }
}
