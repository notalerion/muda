// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from Mouse-First (src/ui/SnapPreview.qml, MIT), styled for muda windows look.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

Item {
    id: root

    property bool active: false
    property real targetX: 0
    property real targetY: 0
    property real targetW: 0
    property real targetH: 0

    Rectangle {
        id: box

        visible: opacity > 0.01
        opacity: root.active && root.targetW > 0 && root.targetH > 0 ? 1 : 0
        x: root.targetX
        y: root.targetY
        width: Math.max(0, root.targetW)
        height: Math.max(0, root.targetH)
        radius: Looks.radius.large
        color: ColorUtils.applyAlpha(Looks.colors.accent, Looks.dark ? 0.22 : 0.18)
        border.color: Looks.colors.accent
        border.width: 2

        Behavior on x {
            NumberAnimation {
                duration: Motion.time(140)
                easing.type: Easing.OutCubic
            }
        }
        Behavior on y {
            NumberAnimation {
                duration: Motion.time(140)
                easing.type: Easing.OutCubic
            }
        }
        Behavior on width {
            NumberAnimation {
                duration: Motion.time(140)
                easing.type: Easing.OutCubic
            }
        }
        Behavior on height {
            NumberAnimation {
                duration: Motion.time(140)
                easing.type: Easing.OutCubic
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: Motion.fading(120)
                easing.type: Easing.OutCubic
            }
        }
    }
}
