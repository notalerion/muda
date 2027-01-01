// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// What every page of this style gets: its look, the data and the way to other pages
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    property var holds: null
    property var holding: null

    readonly property bool narrow: root.width < 620

    spacing: 4

    onHoldsChanged: {
        root.holding?.hold(false);
        root.holding = root.holds;
        root.holding?.hold(true);
    }
    Component.onDestruction: root.holding?.hold(false)

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function go(idx: int, sub: int): void {
        root.nState.go(idx, sub);
    }

    function devicePicture(text: string, other: string): string {
        return root.kit.devicePictureOf(text, other);
    }
}
