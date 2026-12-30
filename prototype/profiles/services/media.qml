import QtQuick

QtObject {
    id: root

    property bool playing: false
    property string title: ""
    property string artist: ""
    property string artUrl: ""
    property string identity: ""
    property bool canNext: false
    property bool canPrevious: false
    property real length: 0

    function position(): real {
        return 0;
    }

    function playPause() {
        playing = !playing;
    }

    function next() {}
    function previous() {}
}
