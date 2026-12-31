// SPDX-License-Identifier: GPL-3.0-or-later
// The last minute as a dot matrix: one column for each second, painted once per new value
import QtQuick

Canvas {
    id: root

    property var ui: null
    property var graph: null
    property int pitch: 7
    readonly property int columns: Math.max(1, Math.min(61, Math.floor(width / pitch)))
    readonly property int rows: Math.max(1, Math.floor(height / pitch))
    readonly property bool alarm: graph?.max === 100 && !graph?.low && (graph?.lines[0]?.values.slice(-1)[0] ?? 0) >= 90

    onGraphChanged: requestPaint()
    onUiChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    Connections {
        target: root.ui

        function onDarkChanged(): void {
            root.requestPaint();
        }
    }

    onPaint: {
        const ctx = getContext("2d");
        ctx.clearRect(0, 0, width, height);
        if (!graph || !ui)
            return;
        const dot = pitch * 0.62, step = (width - dot) / Math.max(1, columns - 1);
        const paint = (x, y, colour) => {
            ctx.fillStyle = colour;
            ctx.beginPath();
            ctx.arc(x + dot / 2, y + dot / 2, dot / 2, 0, 2 * Math.PI);
            ctx.fill();
        };
        const off = String(ui.dotOff), on = String(ui.text), last = String(alarm ? ui.red : ui.text), second = String(ui.dim);
        const values = graph.lines.map(l => l.values);
        for (let c = 0; c < columns; c++) {
            const heights = values.map(v => {
                const value = v[v.length - columns + c];
                return value === undefined ? 0 : Math.max(value > 0 ? 1 : 0, Math.round(rows * Math.min(1, value / graph.max)));
            });
            for (let r = 0; r < rows; r++) {
                const y = height - dot - r * pitch;
                const colour = r < heights[0] ? (c === columns - 1 ? last : on) : r < (heights[1] ?? 0) ? second : off;
                paint(c * step, y, colour);
            }
        }
    }
}
