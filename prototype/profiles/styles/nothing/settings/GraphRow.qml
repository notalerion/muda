// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "pages"

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})
    readonly property var diag: root.control?.source ?? null
    readonly property int which: root.control?.which ?? 0

    implicitHeight: 104

    Words {
        kit: root.kit
        text: String(root.control?.label ?? "")
    }
    Words {
        kit: root.kit
        horizontalAlignment: Text.AlignRight
        font.family: root.kit?.monoFont ?? "Space Mono"
        text: root.diag?.reading(root.which, hover.hovered ? hover.point.position.x / dots.width : -1) ?? ""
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
            const columns = Math.floor((width + pitch - dot) / pitch), rows = Math.floor((height + pitch - dot) / pitch), top = root.diag?.top(root.which) ?? 1;
            for (let c = 0; c < columns; c++) {
                const value = dots.values[Math.floor(c * dots.values.length / columns)];
                const high = value ? Math.max(1, Math.round(value[root.which] / top * rows)) : 0;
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
