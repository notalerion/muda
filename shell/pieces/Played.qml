// SPDX-License-Identifier: GPL-3.0-or-later
// New: hexmusic, dotmusic and the deck of nothing each worked it out for themselves
// How far the song is: `at` in seconds, `part` from 0 to 1. `known` is false for a player that does not say how long it is
import QtQuick
import "Days.js" as Days

Timer {
    id: root

    required property var media
    property bool live: false
    property bool counts: root.known
    readonly property string title: root.media?.title ?? ""
    readonly property real length: root.title !== "" ? root.media.length ?? 0 : 0
    readonly property bool known: root.length > 0
    property real at: 0
    readonly property real part: root.known ? Math.min(1, root.at / root.length) : 0

    readonly property Connections heard: Connections {
        target: root.live ? root.media : null
        ignoreUnknownSignals: true

        function onMoved(): void {
            root.look();
        }
    }

    function look(): void {
        root.at = root.media?.position() ?? 0;
    }

    function clock(seconds: real): string {
        return Days.clock(seconds);
    }

    running: root.live && root.counts && Boolean(root.media?.playing)
    triggeredOnStart: true
    repeat: true
    onTriggered: root.look()
    onTitleChanged: root.at = 0
    onLengthChanged: root.look()
    onLiveChanged: root.look()
}
