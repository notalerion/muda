// SPDX-License-Identifier: GPL-3.0-or-later
// From: the clipboard, launcher, quick settings and calendar of nothing, which each had their own
// The picture of a GlyphPanel: its way in and out and the shade behind it
import QtQuick
import Quickshell
import qs.pieces
import "glyph"

PanelView {
    id: root

    required property ShellScreen screen
    required property var services
    property bool open: false
    property color shade: Theme.scrim
    property real shadeStrength: 1
    readonly property real t: way.progress

    function tr(text: string): string {
        return root.services.i18n?.tr(text) ?? text;
    }

    function close(): void {
        root.closeRequested();
    }

    motion: way

    PanelMotion {
        id: way

        enterTime: Math.round(350 * Motion.factor)
    }

    Rectangle {
        anchors.fill: parent
        color: root.shade
        opacity: root.shadeStrength * way.fade
    }
}
