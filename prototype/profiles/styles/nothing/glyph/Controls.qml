// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/components/Controls.qml
// Back, play (the red one: it lives), forward. services.media does it
import QtQuick

Row {
    id: root

    property real size: 22
    property real play: 52

    readonly property var media: Theme.services?.media ?? null

    spacing: root.size

    Icon {
        anchors.verticalCenter: parent.verticalCenter
        text: "\u{F04AE}"
        font.pixelSize: root.size
        color: root.media?.canPrevious ? Theme.fg : Theme.mute
        TapHandler { onTapped: root.media?.previous() }
    }
    Rectangle {
        width: root.play
        height: root.play
        radius: root.play / 2
        color: Theme.accent
        Icon { anchors.centerIn: parent; text: root.media?.playing ? "\u{F03E4}" : "\u{F040A}"; color: Theme.on(Theme.accent); font.pixelSize: root.play * 0.46 }
        TapHandler { onTapped: root.media?.playPause() }
    }
    Icon {
        anchors.verticalCenter: parent.verticalCenter
        text: "\u{F04AD}"
        font.pixelSize: root.size
        color: root.media?.canNext ? Theme.fg : Theme.mute
        TapHandler { onTapped: root.media?.next() }
    }
}
