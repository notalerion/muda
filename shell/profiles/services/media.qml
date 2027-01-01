pragma ComponentBehavior: Bound

import QtQuick
import qs.services

QtObject {
    id: root

    property bool active: false

    // Somebody went to another place in the song
    signal moved()

    readonly property Connections heard: Connections {
        target: root.active ? Players.active : null

        function onPositionChanged(): void {
            root.moved();
        }
    }

    readonly property bool playing: root.active ? Boolean(Players.active?.isPlaying) : false
    readonly property string title: root.active ? (Players.active?.trackTitle ?? "") : ""
    readonly property bool there: root.playing || root.title !== ""
    readonly property string artist: root.active ? (Players.active?.trackArtist ?? "") : ""
    readonly property string artUrl: root.active ? Players.getArtUrl(Players.active) : ""
    readonly property string identity: root.active && Players.active ? Players.getIdentity(Players.active) : ""
    readonly property bool canNext: root.active ? Boolean(Players.active?.canGoNext) : false
    readonly property bool canPrevious: root.active ? Boolean(Players.active?.canGoPrevious) : false
    // Seconds; 0 when the program does not tell
    readonly property real length: root.active && Players.active?.lengthSupported ? Players.active.length : 0

    // Where it is now. It tells nothing by itself: ask again while it is seen
    function position(): real {
        return root.active && Players.active?.positionSupported ? Players.active.position : 0;
    }

    // Stop what plays after a time: offered, on, left, status, choices(), choose(value), cancel() (services/StopAfter.qml)
    readonly property var stopAfter: StopAfter

    // Only one plays at a time: on, setOn(on) (services/OnePlays.qml)
    readonly property var oneAtATime: Players.oneAtATime

    function playPause(): void {
        Players.tell("togglePlaying");
    }

    function next(): void {
        Players.tell("next");
    }

    function previous(): void {
        Players.tell("previous");
    }
}
