// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Toggle.qml (GPL-3.0)
import QtQuick
import ".."
import "pages"

PillRow {
    id: root

    property bool interactive: false
    readonly property bool arrows: true
    readonly property bool isChecked: Boolean(root.control?.checked ?? false)
    readonly property string titleText: String(root.control?.text ?? "")

    function flip(): void {
        if (!root.control)
            return;
        root.control.checked = !root.isChecked;
        if (typeof root.control.toggled === "function")
            root.control.toggled();
    }

    pillWidth: Math.max(170, root.span(root.titleText) + 96)
    note: String(root.control?.subtext ?? "")
    usable: root.control ? Boolean(root.control.enabled) : true
    over: root.interactive ? area.containsMouse : Boolean(root.control?.hovered ?? false)
    down: root.interactive ? area.pressed : Boolean(root.control?.pressed ?? false)
    focused: root.control?.visualFocus ?? false

    Keys.onLeftPressed: event => {
        event.accepted = root.isChecked;
        if (root.isChecked)
            root.flip();
    }
    Keys.onRightPressed: event => {
        event.accepted = !root.isChecked;
        if (!root.isChecked)
            root.flip();
    }

    Rectangle {
        id: slide

        x: 6
        y: 6
        width: root.isChecked ? parent.width - 12 : height
        height: parent.height - 12
        radius: height / 2
        color: root.isChecked ? root.fg : root.mute

        Behavior on width {
            NumberAnimation {
                duration: Motion.glide
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Motion.enter
            }
        }
        Behavior on color {
            ColorAnimation {
                duration: Motion.glide
            }
        }

        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 20
            anchors.verticalCenter: parent.verticalCenter
            width: 12
            height: 12
            radius: 6
            color: root.isChecked ? root.ink : root.s2
        }
    }

    GlyphLabel {
        x: root.isChecked ? 30 : 76
        width: parent.width - 96
        anchors.verticalCenter: parent.verticalCenter
        text: root.titleText
        elide: Text.ElideRight
        color: root.isChecked ? root.ink : root.over ? root.fg : root.grey

        Behavior on x {
            NumberAnimation {
                duration: Motion.glide
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Motion.enter
            }
        }
        Behavior on color {
            ColorAnimation {
                duration: Motion.glide
            }
        }
    }

    Tap {
        id: area

        anchors.fill: parent
        visible: root.interactive
        enabled: root.interactive && root.usable
        cursorShape: Qt.PointingHandCursor
        onClicked: root.flip()
    }
}
