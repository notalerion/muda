// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Audio.qml, the list of devices (GPL-3.0)
import QtQuick
import qs.pieces
import ".."
import "pages"

PillRow {
    id: root

    readonly property bool isActive: Boolean(root.control?.active ?? false)
    readonly property string labelText: String(root.control?.label ?? "")
    readonly property string iconKey: root.iconOf(String(root.control?.icon ?? ""))
    readonly property real before: root.iconKey === "" ? 28 : 64
    readonly property string badge: root.isActive ? String(root.strings?.defaultLabel ?? "") : ""

    pillWidth: root.before + root.span(root.labelText) + 58 + (root.badge === "" ? 0 : root.span(root.badge) + 18)
    over: area.containsMouse
    down: area.pressed

    Rectangle {
        anchors.fill: parent
        anchors.margins: 6
        visible: root.isActive
        radius: height / 2
        color: root.fg
    }
    SettingsIcon {
        visible: root.iconKey !== ""
        x: 28
        anchors.verticalCenter: parent.verticalCenter
        name: root.iconKey
        size: 20
        color: root.isActive ? root.ink : root.fg
        accentColor: root.accent
    }
    GlyphLabel {
        x: root.before
        width: ending.x - x - 12
        anchors.verticalCenter: parent.verticalCenter
        text: root.labelText
        elide: Text.ElideRight
        color: root.isActive ? root.ink : root.over ? root.fg : root.grey
    }
    Row {
        id: ending

        anchors.right: parent.right
        anchors.rightMargin: 26
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12

        GlyphLabel {
            visible: text !== ""
            text: root.badge
            color: root.ink
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 12
            height: 12
            radius: 6
            color: root.isActive ? root.ink : root.mute
        }
    }
    TapArea {
        id: area

        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (typeof root.control?.activate === "function")
                root.control.activate();
        }
    }
}
