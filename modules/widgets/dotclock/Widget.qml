// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/home/Home.qml
import QtQuick
import "../kit"
import "../kit/dot" as Dot

Item {
    id: root

    property var w
    readonly property color ink: root.w.look.fg
    readonly property bool twelve: root.w.services.taskbar?.get("hours12") === true

    function week(d: date): int {
        const t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
        t.setUTCDate(t.getUTCDate() + 4 - (t.getUTCDay() || 7));
        return Math.ceil(((t - Date.UTC(t.getUTCFullYear(), 0, 1)) / 86400000 + 1) / 7);
    }

    Now {
        id: now

        live: root.w.live
    }

    Dot.Num {
        text: (root.twelve ? String(now.date.getHours() % 12 || 12) : String(now.date.getHours()).padStart(2, "0")) + ":" + String(now.date.getMinutes()).padStart(2, "0")
        font.pixelSize: 300
    }
    Dot.Lb {
        x: 8
        y: 298
        w: root.w
        width: parent.width - x
        elide: Text.ElideRight
        px: 14
        text: `${root.w.locale.toString(now.date, "dddd · d MMMM")} · ${root.w.tr("week %1").arg(root.week(now.date))}`
    }
}
