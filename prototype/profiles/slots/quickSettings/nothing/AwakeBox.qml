// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/quick/Quick.qml
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing/glyph"

Box {
    id: root

    readonly property var power: root.services.power
    readonly property var later: root.power.later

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

    Lb {
        x: 4
        width: parent.width - 8
        elide: Text.ElideRight
        visible: root.later.offered || root.later.on
        text: root.later.on ? root.later.status : root.tr("switch off later")
    }

    Choice {
        visible: root.later.offered
        opts: root.later.actions.map(a => a.text)
        cur: root.later.actions.findIndex(a => a.value === root.later.what)
        onPicked: i => root.later.chooseWhat(root.later.actions[i].value)
    }

    Choice {
        visible: root.later.offered
        readonly property var film: root.later.choices().find(c => c.value.startsWith("film:")) ?? null
        readonly property var values: ["30", "60", "120", ...(film ? [film.value] : [])]

        opts: ["30m", "1h", "2h", ...(film ? [root.tr("film ends")] : [])]
        cur: values.indexOf(root.later.chosen)
        onPicked: i => root.later.choose(values[i])
    }

    Wide {
        visible: Boolean(root.later.on)
        text: root.tr("stay on")
        onTapped: root.later.cancel()
    }
}
