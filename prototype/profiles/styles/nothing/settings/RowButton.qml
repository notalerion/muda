// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Prefs.qml, component Act (GPL-3.0)
import QtQuick
import qs.pieces
import ".."
import "pages"

PillRow {
    id: root

    readonly property string titleText: String(root.control?.text ?? "")
    readonly property string iconKey: root.iconOf(String(root.control?.icon ?? ""))
    readonly property string trailingKey: root.iconOf(String(root.control?.trailingIcon ?? ""))
    readonly property real before: root.iconKey === "" ? 28 : 76
    readonly property real after: root.trailingKey === "" ? 34 : 58

    pillWidth: Math.max(170, root.before + root.span(root.titleText) + root.after)
    note: String(root.control?.subtext ?? "")
    usable: !(root.control?.disabled ?? false)
    over: area.containsMouse
    down: area.pressed

    Rectangle {
        visible: root.iconKey !== ""
        x: 6
        y: 6
        width: 52
        height: 52
        radius: 26
        color: root.over ? root.mute : root.s3

        SettingsIcon {
            anchors.centerIn: parent
            name: root.iconKey
            size: 22
            color: root.fg
            accentColor: root.accent
        }
    }
    GlyphLabel {
        x: root.before
        width: parent.width - root.before - root.after + 6
        anchors.verticalCenter: parent.verticalCenter
        text: root.titleText
        elide: Text.ElideRight
        color: root.control?.sure ? root.danger : root.over || area.activeFocus ? root.fg : root.grey
    }
    SettingsIcon {
        visible: root.trailingKey !== ""
        anchors.right: parent.right
        anchors.rightMargin: 26
        anchors.verticalCenter: parent.verticalCenter
        name: root.trailingKey
        size: 14
        color: root.over ? root.fg : root.grey
        accentColor: root.accent
    }
    TapArea {
        id: area

        anchors.fill: parent
        enabled: root.usable
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
            if (typeof root.control?.clicked === "function")
                root.control.clicked(mouse);
        }
    }
}
