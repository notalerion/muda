import QtQuick

QtObject {
    id: root

    property real volume: 0.5
    property bool muted: false
    property real micVolume: 0.5
    property bool micMuted: false
    property var sinks: []
    property var sources: []
    property var streams: []

    function setVolume(v) {
        volume = Math.max(0, Math.min(1, Number(v) || 0));
    }

    function toggleMute() {
        muted = !muted;
    }

    function setMicVolume(v) {
        micVolume = Math.max(0, Math.min(1, Number(v) || 0));
    }

    function toggleMicMute() {
        micMuted = !micMuted;
    }

    function setSink(id) {}
    function setSource(id) {}
    function setDeviceVolume(id, v) {}
    function toggleDeviceMute(id) {}
    function setStreamVolume(id, v) {}
    function toggleStreamMute(id) {}
}
