// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/home/Home.qml
import QtQuick
import qs.pieces
import "../kit"
import "../kit/dot" as Dot

Item {
    id: root

    property var w
    readonly property color ink: root.w.look.fg

    Now {
        id: now

        live: root.w.live
    }

    Dot.Num {
        text: root.w.clockText(now.date)
        font.pixelSize: 300
    }
    Dot.Lb {
        x: 8
        y: 298
        w: root.w
        width: parent.width - x
        elide: Text.ElideRight
        px: 14
        text: `${root.w.locale.toString(now.date, "dddd · d MMMM")} · ${root.w.tr("week %1").arg(Days.weekOfYear(now.date))}`
    }
}
