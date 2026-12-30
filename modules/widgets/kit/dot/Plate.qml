// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/home/Home.qml
// The ground of a widget: span cells of 220 with gaps of 20, or round
import QtQuick

Rectangle {
    property int span: 1
    property bool round: false

    width: span * 220 + (span - 1) * 20
    height: 220
    radius: round ? 110 : 40
    color: Face.s1
    border { width: 1; color: Face.s2 }
}
