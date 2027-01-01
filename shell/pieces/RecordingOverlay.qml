// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/recorder, where each style had its own
// What stands on a screen while it counts down and records, without a look: when, where the area is, where the strip has room.
// The style draws `content`; only its `strip` takes the pointer. Nothing may be drawn inside the area once it records.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: root

    required property ShellScreen screen
    required property var services
    required property bool committed
    required property string style
    required property Component content
    required property color frame
    // From the edge of the screen, when all of it is recorded
    property int fromTop: 16
    // Of the bar at the lower edge
    property int keptBelow: 0

    readonly property int gap: 12
    readonly property var capture: root.services.capture
    readonly property bool mine: root.screen?.name === root.capture.recordScreen
    readonly property bool counts: root.capture.counting > 0 && root.mine
    // The strip of a whole screen goes to another one: it must not be in the video
    readonly property bool records: root.capture.recording && (root.whole ? !root.mine && root.capture.recordScreen !== "" && root.screen?.name === root.services.wm?.focusedMonitor : root.mine)
    readonly property bool whole: !root.capture.area
    readonly property rect area: root.whole ? Qt.rect(0, 0, root.screen?.width ?? 0, root.screen?.height ?? 0) : Qt.rect(root.capture.area.x - root.screen.x, root.capture.area.y - root.screen.y, root.capture.area.width, root.capture.area.height)

    function placeOf(width: real, height: real): var {
        const a = root.area;
        const room = height + root.gap + 4;
        const above = a.y >= room;
        const below = root.screen.height - a.y - a.height >= room + root.keptBelow;
        const x = Math.max(8, Math.min(root.screen.width - width - 8, a.x + (a.width - width) / 2));
        const y = root.whole ? root.fromTop : above ? a.y - height - root.gap : a.y + a.height + root.gap;
        return { fits: root.whole || above || below, x: Math.round(x), y: Math.round(y) };
    }

    LazyLoader {
        active: root.committed && (root.counts || root.records)

        // qmllint disable uncreatable-type
        component: PanelWindow {
            // qmllint enable uncreatable-type
            screen: root.screen
            color: "transparent"

            WlrLayershell.namespace: `muda-proto-recorder-strip-${root.style}`
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            mask: Region {
                item: drawn.item?.strip ?? null
            }

            Loader {
                id: drawn

                anchors.fill: parent
                sourceComponent: root.content
            }

            Rectangle {
                visible: !root.whole
                x: root.area.x - border.width
                y: root.area.y - border.width
                width: root.area.width + border.width * 2
                height: root.area.height + border.width * 2
                color: "transparent"
                border.width: 2
                border.color: root.frame
            }
        }
    }
}
