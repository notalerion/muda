pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Caelestia.I18n
import Caelestia.Services

Scope {
    id: root

    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
    property var lastWay: null
    // Quickshell keeps its last adapter when the service stops
    readonly property bool available: Boolean(root.adapter) && root.running
    readonly property bool enabled: root.available && root.adapter.enabled && root.lastWay?.asking !== "radio"
    readonly property bool discovering: root.adapter?.discovering ?? false
    // Changing right now, so a switch can wait
    readonly property bool busy: root.adapter?.state === BluetoothAdapterState.Enabling || root.adapter?.state === BluetoothAdapterState.Disabling
    // The name other devices see
    readonly property string ownName: root.adapter?.name ?? ""
    readonly property bool running: bluez.running
    // Why there is no list: service, adapter, off or "" (there is one)
    readonly property string problem: {
        if (root.enabled)
            return "";
        return root.available ? "off" : root.running ? "adapter" : "service";
    }
    readonly property string problemText: ({
            service: Tr.tr("The Bluetooth service is not running"),
            adapter: Tr.tr("No Bluetooth adapter found"),
            off: Tr.tr("Bluetooth is turned off")
        })[root.problem] ?? ""

    readonly property int connectedCount: {
        let count = 0;
        for (const d of root.available ? Bluetooth.devices.values : []) {
            if (d.connected)
                count += 1;
        }
        return count;
    }
    // Connected first, then paired, then those just found; nameless ones last
    readonly property var devices: root.available ? [...Bluetooth.devices.values].map(d => ({
        id: String(d.address ?? ""),
        name: String(d.name || d.deviceName || ""),
        named: Boolean(d.deviceName),
        icon: String(d.icon ?? ""),
        connected: Boolean(d.connected),
        paired: Boolean(d.paired),
        pairing: Boolean(d.pairing) || root.pairing?.id === d.address,
        connecting: d.state === BluetoothDeviceState.Disconnecting || (!d.connected && root.trying.includes(d.address)),
        disconnecting: d.state === BluetoothDeviceState.Disconnecting,
        battery: d.batteryAvailable ? Number(d.battery) : -1,
        percent: d.batteryAvailable ? Math.round(d.battery * 100) : -1
    })).sort((a, b) => (Number(b.connected) - Number(a.connected)) || (Number(b.paired) - Number(a.paired)) || (Number(b.named) - Number(a.named)) || a.name.localeCompare(b.name) || a.id.localeCompare(b.id)) : []

    readonly property bool mayPress: root.devices.some(d => d.connected && !/^(audio|phone|computer)/.test(d.icon))
    readonly property string connectedName: root.devices.find(d => d.connected && d.name)?.name ?? ""

    // The device being paired: { id, name, step, code }. step: wait, confirm (is this the
    // code on the other device?), type (type this code there) or enter (type its code here)
    property var pairing: null
    readonly property string pairingText: ({
            confirm: root.pairing?.code ? Tr.tr("Does the device show the same code?") : Tr.tr("Allow this device to connect?"),
            type: Tr.tr("Type this code on the device, then press Enter there."),
            enter: Tr.tr("Enter the code that the device shows.")
        })[root.pairing?.step] ?? Tr.tr("Connecting...")
    property string error: ""
    property string errorId: ""
    property bool errorAgain: false
    property list<string> trying: []

    // The words of BlueZ, https://github.com/bluez/bluez/blob/5.88/src/error.h, and what they mean, kernel's bt_to_errno().
    // Headphones that play from a telephone are as silent as those that are off: nothing tells the two apart
    readonly property var reasons: [
        { words: /page-timeout|connection-timeout|host is down|timed out/i, again: true, text: Tr.tr("The device doesn't answer. It may be off, too far away, or connected to a phone or another computer. If so, disconnect it there.") },
        { words: /refused|by-remote/i, again: true, text: Tr.tr("The device didn't accept the connection. It may be in use by a phone or another computer. If so, disconnect it there.") },
        { words: /busy|in progress|concurrent/i, again: true, text: Tr.tr("Bluetooth on this computer is busy. Wait a moment, then try again.") },
        { words: /key-missing/i, again: false, text: Tr.tr("Couldn't connect. The device may have forgotten this computer. Remove it here, then pair it again.") }
    ]
    readonly property var unknownReason: ({ again: true, text: Tr.tr("Couldn't connect. The device may be off, too far away, or connected to a phone or another computer.") })

    property int watchers: 0

    function device(id) {
        return Bluetooth.devices.values.find(d => d.address === id) ?? null;
    }

    function setEnabled(on) {
        if (on)
            root.lastWay?.drop();
        else if (root.adapter?.enabled && root.lastWay?.stops("radio", ""))
            return;
        root.switchRadio(on);
    }

    function switchRadio(on) {
        if (!root.adapter)
            return;
        // A radio blocked by the system does not start by itself
        if (on && root.adapter.state === BluetoothAdapterState.Blocked)
            unblock.running = true;
        else
            root.adapter.enabled = Boolean(on);
    }

    function toggle() {
        root.setEnabled(!root.enabled);
    }

    function setDiscovering(on) {
        if (root.adapter && root.adapter.discovering !== Boolean(on) && (root.enabled || !on))
            root.adapter.discovering = Boolean(on);
    }

    // Between watch(true) and watch(false) it looks for new devices
    function watch(on) {
        root.watchers = Math.max(0, root.watchers + (on ? 1 : -1));
        root.setDiscovering(root.watchers > 0);
    }

    onEnabledChanged: {
        if (root.enabled && root.watchers > 0)
            root.setDiscovering(true);
    }

    function clearError() {
        root.error = "";
        root.errorId = "";
        root.errorAgain = false;
    }

    function fail(id, text, again = false) {
        root.errorId = id;
        root.errorAgain = again;
        root.error = text;
    }

    function connectDevice(id) {
        const dev = root.device(id);
        if (!dev || root.trying.includes(id))
            return;
        root.clearError();
        root.trying = [...root.trying, id];
        attempt.createObject(root, {
            address: id,
            command: ["busctl", "--system", "--timeout=60", "call", "org.bluez", dev.dbusPath, "org.bluez.Device1", "Connect"]
        });
    }

    function tryAgain() {
        root.connectDevice(root.errorId);
    }

    function stopTrying(id) {
        root.trying = root.trying.filter(t => t !== id);
    }

    function tried(id, worked, said) {
        if (!root.trying.includes(id))
            return;
        root.stopTrying(id);
        if (worked || !root.enabled || !root.device(id) || /already.connected/i.test(said))
            return;
        const reason = root.reasons.find(r => r.words.test(said)) ?? root.unknownReason;
        root.fail(id, reason.text, reason.again);
    }

    function toggleDevice(id) {
        const dev = root.device(id);
        if (!dev)
            return;
        if (dev.connected) {
            if (!root.lastWay?.stops("disconnect", id))
                root.disconnectDevice(id);
        } else if (dev.paired) {
            root.connectDevice(id);
        } else {
            root.pair(id);
        }
    }

    function pair(id) {
        const dev = root.device(id);
        if (!dev || root.pairing)
            return;
        root.clearError();
        root.pairing = {
            id: id,
            name: String(dev.name || dev.deviceName || id),
            step: "wait",
            code: ""
        };
        agent.running = true;
    }

    // Answers the question of pairing: true, false, or the code typed in
    function answerPairing(answer) {
        if (!root.pairing)
            return;
        if (answer === false) {
            agent.write("no\n");
            root.endPairing("");
            return;
        }
        agent.write(answer === true ? "yes\n" : `${String(answer).replace(/[^0-9A-Za-z]/g, "")}\n`);
        root.pairing = Object.assign({}, root.pairing, {
            step: "wait",
            code: ""
        });
    }

    function endPairing(errorText) {
        const id = root.pairing?.id ?? "";
        root.pairing = null;
        if (errorText)
            root.fail(id, errorText);
        agent.running = false;
    }

    function disconnectDevice(id) {
        root.clearError();
        root.stopTrying(id);
        root.device(id)?.disconnect();
    }

    function paired(id) {
        root.endPairing("");
        const dev = root.device(id);
        if (!dev)
            return;
        dev.trusted = true;
        root.connectDevice(id);
    }

    function forget(id) {
        if (!root.device(id)?.connected || !root.lastWay?.stops("forget", id))
            root.forgetDevice(id);
    }

    function forgetDevice(id) {
        root.clearError();
        root.stopTrying(id);
        root.device(id)?.forget();
    }

    function rename(id, name) {
        const dev = root.device(id);
        if (dev)
            dev.name = String(name).trim();
    }

    // Quickshell's connect() only logs the reason: https://github.com/quickshell-mirror/quickshell/blob/master/src/bluetooth/device.cpp
    Component {
        id: attempt

        Process {
            id: asking

            required property string address
            property bool worked: false

            running: true
            environment: ({ LC_ALL: "C" })
            stderr: StdioCollector {
                id: said
            }
            onExited: code => asking.worked = code === 0 // qmllint disable signal-handler-parameters
            onRunningChanged: {
                if (asking.running)
                    return;
                root.tried(asking.address, asking.worked, said.text);
                asking.destroy();
            }
        }
    }

    Connections {
        target: root.errorId !== "" ? root.device(root.errorId) : null

        function onConnectedChanged(): void {
            if (root.device(root.errorId)?.connected)
                root.clearError();
        }
    }

    // Quickshell cannot answer the questions of pairing. It pairs and runs only while something is being paired
    Process {
        id: agent

        command: ["python3", Qt.resolvedUrl("bluetooth_agent.py").toString().replace(/^file:\/\//, ""), root.device(root.pairing?.id ?? "")?.dbusPath ?? ""]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => agent.read(line)
        }
        stderr: SplitParser {
            onRead: line => console.warn(`[bluetooth] ${line}`)
        }
        // When it cannot start, no end is told either
        onRunningChanged: {
            if (!agent.running && root.pairing)
                root.endPairing(Tr.tr("Couldn't pair. Try again."));
        }

        function read(line: string): void {
            const said = JSON.parse(line);
            if (!root.pairing)
                return;
            if (said.step === "paired")
                root.paired(root.pairing.id);
            else if (said.step === "failed")
                root.endPairing(Tr.tr("Couldn't pair. Put the device in pairing mode and try again."));
            else
                root.pairing = Object.assign({}, root.pairing, { step: said.step, code: said.code });
        }
    }

    Process {
        id: unblock

        command: ["rfkill", "unblock", "bluetooth"]
        onExited: {
            if (root.adapter)
                root.adapter.enabled = true;
        }
    }

    // Tells "no adapter" from "service stopped"
    BusWatch {
        id: bluez

        service: "org.bluez"
    }
}
