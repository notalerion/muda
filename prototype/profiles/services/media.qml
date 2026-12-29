import QtQuick

QtObject {
    id: root

    property bool playing: false
    property string title: ""
    property string artist: ""
    property string artUrl: ""

    function playPause() {
        playing = !playing;
    }

    function next() {}
    function previous() {}
}
