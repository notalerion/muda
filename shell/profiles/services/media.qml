pragma ComponentBehavior: Bound

import QtQuick
import qs.services

QtObject {
    id: root

    property bool active: false

    readonly property bool playing: root.active ? Boolean(Players.active?.isPlaying) : false
    readonly property string title: root.active ? (Players.active?.trackTitle ?? "") : ""
    readonly property string artist: root.active ? (Players.active?.trackArtist ?? "") : ""
    readonly property string artUrl: root.active ? Players.getArtUrl(Players.active) : ""

    function playPause() {
        if (Players.active?.canTogglePlaying)
            Players.active.togglePlaying();
    }

    function next() {
        if (Players.active?.canGoNext)
            Players.active.next();
    }

    function previous() {
        if (Players.active?.canGoPrevious)
            Players.active.previous();
    }
}
