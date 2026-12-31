// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/quick/Quick.qml
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing/glyph"

Rectangle {
    id: root

    required property var services
    default property alias inside: list.data

    signal settingsRequested(page: string)

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    width: parent?.width ?? 0
    height: list.height + 28
    radius: Theme.corner(28)
    color: Theme.tile("quick")

    Column {
        id: list

        x: 14
        y: 14
        width: parent.width - 28
        spacing: 6
    }
}
