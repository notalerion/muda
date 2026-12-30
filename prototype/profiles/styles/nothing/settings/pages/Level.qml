// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import ".."

Item {
    id: root

    property var kit: null
    property string icon: ""
    property string title: ""
    property real level: 0
    property var words: null

    signal moved(level: real)

    width: Math.min(parent?.width ?? 0, dial.width + 36)
    height: dial.height + 18

    Dial {
        id: dial

        kit: root.kit
        enabled: root.enabled
        label: root.title
        value: Math.round(root.level * 100)
        text: typeof root.words === "function" ? root.words(dial.v / 100) : String(Math.round(dial.v))
        onMoved: v => root.moved(v / 100)
    }
}
