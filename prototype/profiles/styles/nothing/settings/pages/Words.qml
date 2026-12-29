// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Quiet text under or between rows
Text {
    id: root

    property var kit: null
    property bool bad: false

    x: 18
    width: (parent?.width ?? 0) - 36
    visible: text !== ""
    topPadding: 6
    bottomPadding: 8
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
    color: (root.bad ? root.kit?.danger : root.kit?.subfg) ?? "#8c8c8c"
    font.family: root.kit?.fontFamily ?? "Space Grotesk"
    font.pixelSize: 12
}
