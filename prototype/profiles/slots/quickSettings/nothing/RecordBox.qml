// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/quick/Rec.qml
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/nothing/glyph"

Box {
    id: root

    required property QuickSwitches switches
    readonly property var capture: root.services.capture

    Lb {
        x: 4
        text: `${root.tr("recording")} · ${String(root.capture.folder ?? "").split("/").pop()}`
    }

    Repeater {
        model: [["sound", root.tr("sound")], ["mic", root.tr("mic")], ["countdown", root.tr("3, 2, 1")]]

        Choice {
            required property var modelData

            label: modelData[1]
            opts: [root.tr("off"), root.tr("on")]
            cur: root.capture[modelData[0]] ? 1 : 0
            onPicked: i => root.capture.set(modelData[0], i === 1)
        }
    }

    Row {
        width: parent.width
        spacing: 6

        Wide {
            width: root.switches.recording ? parent.width : (parent.width - 6) / 2
            text: root.switches.recording ? root.tr("stop recording") : root.tr("record the screen")
            live: root.switches.recording
            onTapped: root.switches.record(false)
        }

        Wide {
            visible: !root.switches.recording
            width: (parent.width - 6) / 2
            text: root.tr("record an area")
            onTapped: root.switches.record(true)
        }
    }
}
