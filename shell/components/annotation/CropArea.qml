// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at RegionSelect of shell/modules/overlays, which is bound to whole screens
import QtQuick
import qs.pieces

MouseArea {
    id: root

    required property size picture
    required property point origin
    required property real zoom
    required property color frame
    property rect area
    readonly property bool cut: area.width > 0 && area.height > 0
    readonly property rect shown: root.cut ? Qt.rect((area.x - origin.x) * zoom, (area.y - origin.y) * zoom, area.width * zoom, area.height * zoom) : Qt.rect(0, 0, width, height)

    property point start

    function at(event: MouseEvent): point {
        return Snip.inside(Qt.point(event.x / zoom + origin.x, event.y / zoom + origin.y), picture);
    }

    function drop(): void {
        area = Snip.NONE;
    }

    onPressed: event => {
        start = at(event);
        drop();
    }
    onPositionChanged: event => {
        if (pressed)
            area = Snip.rounded(Snip.between(start, at(event)));
    }

    Cutout {
        anchors.fill: parent
        visible: root.cut
        tone: Qt.alpha("black", 0.55)
        hole: root.shown
    }
    Rectangle {
        visible: root.cut
        x: root.shown.x - border.width
        y: root.shown.y - border.width
        width: root.shown.width + border.width * 2
        height: root.shown.height + border.width * 2
        color: "transparent"
        border.width: 2
        border.color: root.frame
    }
}
