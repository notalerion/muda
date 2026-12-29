import QtQuick

QtObject {
    id: root

    property bool available: false
    property bool enabled: false
    property bool busy: false
    property bool running: true
    property string ownName: ""
    property string problem: root.enabled ? "" : root.available ? "off" : "adapter"
    property string problemText: root.enabled ? "" : root.available ? "Bluetooth is turned off" : "No Bluetooth adapter found"
    property int connectedCount: 0
    property bool discovering: false
    property var devices: []
    property var pairing: null
    property string error: ""
    property string errorId: ""

    function setEnabled(on) {
        enabled = !!on;
    }

    function toggle() {
        enabled = !enabled;
    }

    function setDiscovering(on) {
        discovering = !!on;
    }

    function watch(on) {
        discovering = !!on;
    }

    function clearError() {
        error = "";
        errorId = "";
    }

    function connectDevice(id) {}

    function toggleDevice(id) {}

    function pair(id) {}

    function answerPairing(answer) {}

    function forget(id) {}

    function rename(id, name) {}
}
