// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/quick/Quick.qml
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing/glyph"

Box {
    id: root

    readonly property var power: root.services.power

    Lb {
        x: 4
        text: root.power.awake ? `${root.tr("stays awake")}${root.power.awakeLeft ? ` · ${root.power.awakeLeft}` : ""}` : root.tr("stay awake for")
    }

    Choice {
        readonly property var spans: [30, 60, 120, 240, 0]

        opts: spans.map(m => m === 0 ? root.tr("always") : m === 30 ? "30m" : `${m / 60}h`)
        cur: root.power.awakeByHand && !root.power.awakeUntil ? 4 : -1
        onPicked: i => root.power.keepAwake(spans[i])
    }

    Wide {
        visible: Boolean(root.power.awakeByHand)
        text: root.tr("let it sleep")
        onTapped: root.power.keepAwake(-1)
    }
}
