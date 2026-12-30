pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Caelestia.I18n

Scope {
    id: root

    property bool active: false

    readonly property BluetoothAdapter adapter: root.active ? Bluetooth.defaultAdapter : null
    // Quickshell keeps its last adapter when the service stops
    readonly property bool available: Boolean(root.adapter) && root.running
    readonly property bool enabled: root.available && root.adapter.enabled
    readonly property bool discovering: root.adapter?.discovering ?? false
    // Changing right now, so a switch can wait
    readonly property bool busy: root.adapter?.state === BluetoothAdapterState.Enabling || root.adapter?.state === BluetoothAdapterState.Disabling
    // The name other devices see
    readonly property string ownName: root.adapter?.name ?? ""
    property bool running: true
    // Why there is no list: service, adapter, off or "" (there is one)
    readonly property string problem: {
        if (!root.active || root.enabled)
            return "";
        return root.available ? "off" : root.running ? "adapter" : "service";
    }
    readonly property string problemText: ({
            service: Tr.tr("The Bluetooth service is not running"),
            adapter: Tr.tr("No Bluetooth adapter found"),
            off: Tr.tr("Bluetooth is turned off")
        })[root.problem] ?? ""

    readonly property int connectedCount: {
        if (!root.active)
            return 0;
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
        icon: String(d.icon ?? ""),
        connected: Boolean(d.connected),
        paired: Boolean(d.paired),
        pairing: Boolean(d.pairing) || root.pairing?.id === d.address,
        connecting: d.state === BluetoothDeviceState.Connecting || d.state === BluetoothDeviceState.Disconnecting,
        disconnecting: d.state === BluetoothDeviceState.Disconnecting,
        battery: d.batteryAvailable ? Number(d.battery) : -1
    })).sort((a, b) => (Number(b.connected) - Number(a.connected)) || (Number(b.paired) - Number(a.paired)) || a.name.localeCompare(b.name) || a.id.localeCompare(b.id)) : []

    // The device being paired: { id, name, step, code }. step: wait, confirm (is this the
    // code on the other device?), type (type this code there) or enter (type its code here)
    property var pairing: null
    property string error: ""
    property string errorId: ""

    property int watchers: 0

    function device(id) {
        return Bluetooth.devices.values.find(d => d.address === id) ?? null;
    }

    function setEnabled(on) {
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
    onActiveChanged: {
        if (!root.active)
            root.setDiscovering(false);
    }

    function clearError() {
        root.error = "";
        root.errorId = "";
    }

    function fail(id, text) {
        root.errorId = id;
        root.error = text;
    }

    function connectDevice(id) {
        const dev = root.device(id);
        if (!dev)
            return;
        root.clearError();
        attempt.target = dev;
        dev.connect();
    }

    function toggleDevice(id) {
        const dev = root.device(id);
        if (!dev)
            return;
        if (dev.connected) {
            root.clearError();
            attempt.target = null;
            dev.disconnect();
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
        const dev = root.device(id);
        root.pairing = null;
        if (dev && !dev.paired)
            dev.cancelPair();
        if (errorText)
            root.fail(id, errorText);
        agent.running = false;
    }

    function forget(id) {
        root.clearError();
        root.device(id)?.forget();
    }

    function rename(id, name) {
        const dev = root.device(id);
        if (dev)
            dev.name = String(name).trim();
    }

    // Pairing: told by the device itself, because the agent only carries the code
    Connections {
        target: root.pairing ? root.device(root.pairing.id) : null

        function onPairedChanged(): void {
            const dev = root.device(root.pairing?.id ?? "");
            if (!dev?.paired)
                return;
            dev.trusted = true;
            const id = dev.address;
            root.endPairing("");
            root.connectDevice(id);
        }

        function onPairingChanged(): void {
            const dev = root.device(root.pairing?.id ?? "");
            if (dev && !dev.pairing && !dev.paired)
                pairingOver.start();
        }
    }

    Timer {
        id: pairingOver

        interval: 300
        onTriggered: {
            const dev = root.device(root.pairing?.id ?? "");
            if (root.pairing && !dev?.pairing && !dev?.paired)
                root.endPairing(Tr.tr("Couldn't pair. Put the device in pairing mode and try again."));
        }
    }

    Connections {
        id: attempt

        target: null

        function onStateChanged(): void {
            const dev = attempt.target as BluetoothDevice;
            if (!dev || dev.state === BluetoothDeviceState.Connecting)
                return;
            attempt.target = null;
            if (dev.state === BluetoothDeviceState.Disconnected)
                root.fail(dev.address, Tr.tr("Couldn't connect. Check that the device is on and near."));
        }
    }

    // Quickshell cannot answer the questions of pairing; the tool that comes with BlueZ can.
    // It runs only while something is being paired
    Process {
        id: agent

        property string seen: ""

        command: ["bluetoothctl", "--agent", "KeyboardDisplay"]
        stdinEnabled: true
        environment: ({
                LANG: "C.UTF-8",
                LC_ALL: "C.UTF-8"
            })
        stdout: SplitParser {
            splitMarker: ""
            onRead: data => agent.read(data)
        }
        onStarted: agent.seen = ""
        // Without the tool it never starts, and no end is told either
        onRunningChanged: {
            if (!agent.running && root.pairing)
                root.endPairing(Tr.tr("Couldn't pair. Try again."));
        }

        function read(data: string): void {
            // Without colours and control characters
            agent.seen = (agent.seen + data.replace(/\x1b\[[0-9;]*[A-Za-z]/g, "").replace(/[\x00-\x09\x0b-\x1f]/g, "")).slice(-2000);
            const text = agent.seen;
            const step = (name, code) => {
                agent.seen = "";
                root.pairing = Object.assign({}, root.pairing, {
                    step: name,
                    code: code
                });
            };
            if (!root.pairing)
                return;
            let m;
            if (/Agent registered/.test(text)) {
                agent.seen = "";
                agent.write("default-agent\n");
            } else if (/Default agent request successful/.test(text)) {
                agent.seen = "";
                root.device(root.pairing.id)?.pair();
            } else if ((m = /Confirm passkey (\d+) \(yes\/no\)/.exec(text))) {
                step("confirm", m[1].padStart(6, "0"));
            } else if ((m = /\] (?:Passkey|PIN code): (\w+)/.exec(text))) {
                step("type", m[1]);
            } else if (/Enter (?:passkey|PIN code)[^:]*:/.test(text)) {
                step("enter", "");
            } else if (/(?:Accept pairing|Authorize service)[^:]*:/.test(text)) {
                step("confirm", "");
            }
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

    // Watches org.bluez on the system bus instead of polling every 5 s
    Process {
        id: serviceMonitor

        running: root.active
        command: ["dbus-monitor", "--system", "type='signal',sender='org.freedesktop.DBus',interface='org.freedesktop.DBus',member='NameOwnerChanged',arg0='org.bluez'"]
        stdout: SplitParser {
            onRead: line => {
                if (line.includes("NameOwnerChanged"))
                    serviceCheck.running = true;
            }
        }
    }

    // Tells "no adapter" from "service stopped"; asked once at start and on NameOwnerChanged
    Process {
        id: serviceCheck

        running: root.active
        command: ["busctl", "--system", "call", "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameHasOwner", "s", "org.bluez"]
        stdout: StdioCollector {
            onStreamFinished: root.running = !text.includes("false")
        }
    }
}
