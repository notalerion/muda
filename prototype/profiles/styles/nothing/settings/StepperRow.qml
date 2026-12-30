// SPDX-License-Identifier: GPL-3.0-or-later
// New: glyph-rice has no number with two buttons; the pill and circles of its component Act
pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "pages"

PillRow {
    id: root

    readonly property string labelText: String(root.control?.label ?? "")
    readonly property real minVal: Number(root.control?.from ?? 0)
    readonly property real maxVal: Number(root.control?.to ?? 99)
    readonly property real stepVal: Math.max(0.0001, Number(root.control?.stepSize ?? 1))
    readonly property real currentVal: Number(root.control?.value ?? 0)

    function stepBy(dir: int): void {
        const next = Math.max(root.minVal, Math.min(root.maxVal, Math.round((root.currentVal + dir * root.stepVal) * 10000) / 10000));
        if (next !== root.currentVal && typeof root.control?.moved === "function")
            root.control.moved(next);
    }

    pillWidth: root.span(root.labelText) + 48 + setter.width + 6
    note: String(root.control?.subtext ?? "")
    usable: root.control?.enabled ?? true
    focused: keys.activeFocus

    component Step: Rectangle {
        id: step

        required property int dir
        readonly property bool able: root.usable && (step.dir < 0 ? root.currentVal > root.minVal : root.currentVal < root.maxVal)

        width: 52
        height: 52
        radius: 26
        opacity: step.able ? 1 : 0.35
        color: press.pressed ? root.fg : press.containsMouse ? root.mute : root.s3

        SettingsIcon {
            anchors.centerIn: parent
            name: step.dir < 0 ? "minus" : "plus"
            size: 16
            color: press.pressed ? root.ink : root.fg
            accentColor: root.accent
        }
        MouseArea {
            id: press

            anchors.fill: parent
            enabled: step.able
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.stepBy(step.dir)
        }
    }

    Item {
        id: keys

        anchors.fill: parent
        activeFocusOnTab: root.usable
        Accessible.role: Accessible.SpinBox
        Accessible.name: root.labelText
        Keys.onLeftPressed: root.stepBy(-1)
        Keys.onRightPressed: root.stepBy(1)
    }
    GlyphLabel {
        x: 28
        width: setter.x - x - 14
        anchors.verticalCenter: parent.verticalCenter
        text: root.labelText
        elide: Text.ElideRight
        color: root.focused ? root.fg : root.grey
    }
    Row {
        id: setter

        anchors.right: parent.right
        anchors.rightMargin: 6
        y: 6

        Step {
            dir: -1
        }
        GlyphNum {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(88, implicitWidth + 28)
            horizontalAlignment: Text.AlignHCenter
            px: 30
            text: Number.isInteger(root.currentVal) ? String(root.currentVal) : String(Math.round(root.currentVal * 100) / 100)
            color: root.fg
        }
        Step {
            dir: 1
        }
    }
    MouseArea {
        property real turned: 0

        anchors.fill: parent
        enabled: root.usable && root.focused
        acceptedButtons: Qt.NoButton
        onWheel: wheel => {
            turned += wheel.angleDelta.y;
            const steps = Math.trunc(turned / 120);
            turned -= steps * 120;
            if (steps !== 0)
                root.stepBy(steps);
        }
    }
}
