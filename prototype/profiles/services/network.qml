import QtQuick

QtObject {
    id: root

    property string link: root.connected ? root.type : ""
    property bool connected: true
    property string type: "wifi"
    property string internet: "full"
    readonly property bool online: root.connected && (root.internet === "full" || root.internet === "unknown")
    property string ssid: ""
    property bool running: true
    property bool wifiAvailable: true
    property bool wifiEnabled: true
    property string wifiProblem: root.airplane ? "airplane" : root.wifiEnabled ? "" : "off"
    property string wifiProblemText: root.airplane ? "Airplane mode is on" : root.wifiEnabled ? "" : "Wi-Fi is turned off"
    property string internetText: root.online ? "Internet access" : root.connected ? "No internet access" : "Not connected"
    property int strength: 100
    property bool scanning: false
    property var networks: []
    property var known: []
    property var cards: []
    property string connectingSsid: ""
    property string connectError: ""
    property string connectErrorSsid: ""
    property string connectErrorKind: ""
    property bool airplane: false
    property var vpns: []

    function setWifi(on) {
        wifiEnabled = !!on;
        if (on)
            airplane = false;
    }

    function toggleWifi() {
        setWifi(!wifiEnabled);
    }

    function setAirplane(on) {
        airplane = !!on;
        wifiEnabled = !on;
    }

    function rescan() {}

    function watch(on) {}

    function clearError() {
        connectError = "";
        connectErrorSsid = "";
        connectErrorKind = "";
    }

    function connect(targetSsid, pw, autoconnect) {
        clearError();
    }

    function addNetwork(ssid, pw, security, done) {}

    function disconnect() {}

    function forget(ssid) {}

    function setAutoconnect(ssid, on) {}

    function setProfileAutoconnect(uuid, on) {}

    function setMetered(uuid, choice) {}

    function setCard(id, on) {}

    function readAddress(uuid, done) {}

    function writeAddress(uuid, config, done) {}

    function toggleVpn(index) {}

    function addVpn(data) {
        root.vpns = [...root.vpns, { index: root.vpns.length, id: data.name, name: data.displayName || data.name, selected: false, connected: false, busy: false, error: "" }];
    }

    function removeVpn(index) {
        root.vpns = root.vpns.filter(v => v.index !== index).map((v, i) => Object.assign({}, v, { index: i }));
    }

    function refreshVpn() {}
}
