// SPDX-License-Identifier: GPL-3.0-or-later
// New: hexmusic and dotmusic each worked it out, one by asking Mpris itself
// How far the song is, 0 to 1. `known` is false for a player that does not say
import QtQuick

Timer {
    id: root

    required property var media
    property bool live: false
    readonly property string title: root.media?.title ?? ""
    readonly property real length: root.title !== "" ? root.media.length ?? 0 : 0
    readonly property bool known: root.length > 0
    property real part: 0

    function look(): void {
        root.part = root.known ? Math.min(1, root.media.position() / root.length) : 0;
    }

    running: root.live && root.known && Boolean(root.media.playing)
    triggeredOnStart: true
    repeat: true
    onTriggered: root.look()
    onTitleChanged: root.part = 0
    onLengthChanged: root.look()
    onLiveChanged: root.look()
}
