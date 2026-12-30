// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Prefs.qml, component Act (GPL-3.0)
import QtQuick

Item {
    id: root

    property var kit: null
    property bool usable: true

    signal clicked

    width: pill.width + 12
    height: 76

    Pill {
        id: pill

        y: 10
        kit: root.kit
        text: root.kit?.tr("Reset") ?? "Reset"
        enabled: root.usable
        onClicked: root.clicked()
    }
}
