// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property int count: 48
    readonly property string shape: root.w.settings.shape ?? "up"

    Levels {
        id: sound

        count: root.count
        wanted: root.w.live && (root.w.trial || Boolean(root.w.services.media?.playing))
    }

    Ink {
        id: tint

        visible: false
        tone: root.w.settings.tone ?? "white"
    }

    Repeater {
        model: root.count

        delegate: Rectangle {
            required property int index
            readonly property real level: Math.min(1, (Number(sound.values[index]) || 0) / 100)

            x: index * root.width / root.count
            width: root.width / root.count - 5
            height: root.shape === "dots" ? width : Math.max(3, level * root.height)
            y: root.shape === "both" ? (root.height - height) / 2 : root.shape === "dots" ? (root.height - height) * (1 - level) : root.height - height
            radius: root.shape === "up" ? 1 : width / 2
            color: tint.color
        }
    }
}
