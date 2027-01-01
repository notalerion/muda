// SPDX-License-Identifier: GPL-3.0-or-later
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Caelestia.I18n
import Caelestia.Services
import qs.services
import qs.utils
import "reserve.js" as R

// Backup power: a part of the battery is kept back. The charge that everybody shows comes from here and is empty
// before the battery is; then `on`, with the time that is left, until a charger comes or the computer is switched off.
// What is saved meanwhile: daemons/ReserveMode.qml. How it looks: modules/reserve and the parts of the styles.
Singleton {
    id: root

    readonly property var device: UPower.displayDevice
    readonly property bool hasBattery: root.device.ready && root.device.isLaptopBattery
    readonly property bool onBattery: Charge.falling

    // --- The charge

    readonly property real real: root.hasBattery ? root.device.percentage * 100 : 100
    readonly property int realPercent: Math.round(root.real)
    // Without the part kept back. Never rises on battery
    property real charge: 100
    // Whole percent; 0 only when the backup power is what is left
    readonly property int percent: root.on || root.charge <= 0 ? 0 : Math.max(1, Math.round(root.charge))
    // Percent of the battery kept back
    readonly property int held: root.enabled ? Math.max(5, Math.min(12, root.stored.held ?? 8)) : 0
    // Until the shown charge is empty or the battery full; 0: not known
    readonly property real secondsLeft: !root.hasBattery ? 0 : root.on ? Math.max(0, root.seconds) : root.onBattery ? (root.real > 0 ? root.device.timeToEmpty * Math.max(0, root.real - root.held) / root.real : 0) : root.device.timeToFull

    // --- Settings and state, in reserve.json

    readonly property bool enabled: root.stored.enabled !== false
    readonly property bool showReal: root.stored.showReal === true
    readonly property bool on: root.settled && root.stored.on === true
    readonly property alias stored: kept.stored
    readonly property bool settled: kept.settled

    function save(part: var): void {
        kept.change(part);
    }

    function setEnabled(on: bool): void {
        root.save({ enabled: on });
        root.charge = 100;
        if (!on && root.on)
            root.end();
        root.look();
    }

    function setShowReal(on: bool): void {
        root.save({ showReal: on });
    }

    // --- Time left

    // -1: not known yet
    property real seconds: -1
    readonly property int shownSeconds: root.seconds < 0 ? -1 : R.round(root.seconds)
    readonly property int minutes: root.shownSeconds < 0 ? -1 : Math.floor(root.shownSeconds / 60)
    property bool about: false
    readonly property bool urgent: root.on && root.shownSeconds >= 0 && root.shownSeconds < 300
    // "18 min", "2 min 30 s"
    readonly property string timeText: {
        const s = root.shownSeconds;
        if (s < 0)
            return "";
        if (s < 60)
            return Tr.tr("%1 s").arg(Math.max(30, s));
        return s % 60 === 0 ? Tr.tr("%1 min").arg(s / 60) : Tr.tr("%1 min %2 s").arg(Math.floor(s / 60)).arg(s % 60);
    }
    // For next to the battery: "18m", "2:30"
    readonly property string shortText: root.ending ? `0:${String(root.endsIn).padStart(2, "0")}` : root.shownSeconds < 0 ? "" : root.shownSeconds % 60 === 0 ? `${root.minutes}m` : `${root.minutes}:30`
    readonly property string leftText: root.ending ? Tr.tr("Shutting down in %1 s").arg(root.endsIn) : root.timeText === "" ? Tr.tr("Save your work") : root.about ? Tr.tr("About %1 left").arg(root.timeText) : Tr.tr("%1 left").arg(root.timeText)
    // 0 to 1 of the time there was, for a ring
    readonly property real part: root.seconds < 0 ? 1 : Math.max(0, Math.min(1, root.seconds / Math.max(60, root.most)))
    property real most: 0

    // What Wi-Fi takes when it only waits; -1: it is not worth a number
    readonly property int wifiGain: {
        const watts = root.watts;
        const more = watts > 1.5 && root.seconds > 0 ? Math.floor(root.seconds * (watts / (watts - 0.8) - 1) / 60) : 0;
        return more >= 1 ? more : -1;
    }

    // The screen, percent
    readonly property int dim: 15
    readonly property var changed: Holds.by("reserve")
    readonly property bool wifiOff: root.changed.includes("wifi")
    // What was switched off, in words
    readonly property var saving: !root.on ? [] : [
        [root.changed.some(t => t.startsWith("backlight ")), Tr.tr("Screen at %1%").arg(root.dim)],
        [Saver.slowed, Tr.tr("%1 Hz").arg(Math.round(Saver.slowed?.set ?? 0))],
        [root.changed.some(t => t.startsWith("leds ")), Tr.tr("Keyboard light off")],
        [Power.hasProfiles, Tr.tr("Processor at its lowest")],
        [root.changed.includes("bluetooth"), Tr.tr("Bluetooth off")],
        [root.wifiOff, Tr.tr("Wi-Fi off")],
        [true, Tr.tr("Effects off")],
        [true, Tr.tr("Updates and backups wait")]
    ].filter(([done]) => done).map(([, words]) => words)
    signal turnWifiOff

    // The change happened just now, not before a restart of the shell
    signal begun
    // The small panel: the name of its screen, "" closed
    property string panel: ""
    // The side of the bar: top, bottom, left or right
    property string panelEdge: "bottom"

    function togglePanel(screen: string, edge: string): void {
        root.panelEdge = edge;
        root.panel = root.panel === screen || root.ending ? "" : screen;
    }

    property var estimate: null
    property real watts: 0
    // From here on this session's consumption counts for the next time
    property var mark: null
    property int weak: 0
    property int empty: 0

    // --- The end

    property int endsIn: -1
    readonly property bool ending: root.endsIn >= 0

    // Programs are asked to close, so that they save or ask; then the computer goes off
    function closeAll(): void {
        Recording.end();
        for (const t of Hypr.toplevels.values) {
            const sel = Hypr.windowAddress(t.address);
            if (sel)
                Hypr.dispatch(`hl.dsp.window.close({ window = ${Hypr.luaString(sel)} })`);
        }
    }

    function shutDown(): void {
        if (root.ending && root.endsIn <= 8)
            return;
        root.closeAll();
        root.endsIn = 8;
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.ending
        onTriggered: {
            root.endsIn--;
            if (root.endsIn === 20)
                root.closeAll();
            if (root.endsIn === 0) {
                root.learn();
                SessionManager.poweroff();
                // Still here then: something held it back, such as an update that is being written. Again soon
                root.endsIn = 15;
            }
        }
    }

    // --- Doing it

    function look(): void {
        if (!root.settled || !root.hasBattery)
            return;
        const next = R.shown(root.real, root.held);
        root.charge = root.onBattery && root.sure ? Math.min(root.charge, next) : next;
        if (!root.sure)
            return;
        if (root.onBattery && root.enabled && !root.on && root.real <= root.held)
            root.begin();
        root.measureHeld();
    }

    // Another part is kept back only while it charges and is nearly full, where nobody sees the number jump
    function measureHeld(): void {
        if (root.stored.held !== undefined && (root.onBattery || root.real < 80) || !(root.device.energyCapacity > 0))
            return;
        const next = R.held(root.stored.watts ?? 0, root.device.energyCapacity, root.device.healthPercentage > 0 ? root.device.energyCapacity * 100 / root.device.healthPercentage : 0);
        if (next !== root.stored.held)
            root.save({ held: next });
    }

    function begin(): void {
        root.save({ on: true, since: Date.now() });
        root.restartEstimate();
        root.begun();
    }

    function restartEstimate(): void {
        root.estimate = null;
        root.mark = null;
        root.seconds = -1;
        root.most = 0;
        reader.look();
    }

    function end(): void {
        root.learn();
        root.panel = "";
        root.endsIn = -1;
        root.save({ on: false });
        root.estimate = null;
        root.mark = null;
        root.seconds = -1;
        root.look();
    }

    function learn(): void {
        const mark = root.mark;
        if (!root.on || !mark || mark.now - mark.at < 180000)
            return;
        const watts = (mark.energy - mark.left) * 3600000 / (mark.now - mark.at);
        if (watts > 1 && watts < 60)
            root.save({ watts: Math.round((root.stored.watts > 0 ? (root.stored.watts + watts) / 2 : watts) * 100) / 100 });
    }

    onRealChanged: root.look()
    onHasBatteryChanged: root.arrive()
    onHeldChanged: root.look()
    onOnBatteryChanged: {
        root.weak = root.empty = 0;
        if (root.onBattery) {
            plugged.stop();
        } else {
            root.endsIn = -1;
            if (root.on)
                plugged.restart();
        }
        root.look();
    }

    // At the start UPower tells the charger after the charge: nothing is decided before the kernel has said it
    property bool sure: false

    function arrive(): void {
        root.look();
        if (!root.sure && root.settled && root.device.ready)
            reader.look();
    }

    function beSure(discharging: bool): void {
        if (root.sure || !root.settled || !root.device.ready)
            return;
        root.sure = true;
        // Charged while the shell did not run, or a disk that is now in a computer without a battery
        if (root.on && (!discharging && !root.onBattery || root.real > root.held + 1))
            root.end();
        root.look();
    }

    // A loose plug must not make everything go on and off
    Timer {
        id: plugged

        interval: 3000
        onTriggered: {
            if (root.on && !root.onBattery)
                root.end();
        }
    }

    Connections {
        target: UPower.displayDevice

        function onReadyChanged(): void {
            root.arrive();
        }
    }

    // The time asleep is no measurement
    Connections {
        target: SessionManager

        function onResumed(): void {
            if (root.on)
                root.restartEstimate();
        }
    }

    function sample(now: real, said: var): void {
        if (!root.onBattery)
            return;
        const known = said.full > 0;
        const full = known ? said.full : root.device.energyCapacity;
        const energy = known ? said.energy : root.device.energy;
        const power = said.power > 0 ? said.power : Math.abs(root.device.changeRate);

        // Old batteries fall suddenly while they still claim a charge: their voltage says so
        root.weak = said.cell > 0 && said.cell < 3.35 ? root.weak + 1 : 0;
        root.empty = said.cell > 0 && said.cell < 3.2 ? root.empty + 1 : 0;
        if (root.weak >= 3 && root.enabled && !root.on)
            root.begin();
        if (!(full > 0))
            return;

        if (root.estimate === null) {
            root.estimate = R.begin(now, root.on ? root.stored.watts ?? 0 : 0, R.loss(said.full, said.design));
            root.about = true;
        }
        root.seconds = R.step(root.estimate, now, energy, full, power);
        root.watts = root.estimate.watts;
        root.most = Math.max(root.most, root.seconds);
        root.about = now - root.estimate.start < 20000;
        if (root.on && now - root.estimate.start >= 60000)
            root.mark = root.mark ? Object.assign(root.mark, { now, left: energy }) : { at: now, energy, now, left: energy };
        if (!root.ending && (root.seconds <= 60 || root.empty >= 3)) {
            root.panel = "";
            root.endsIn = 60;
        }
    }

    // Read by itself only where it matters
    Timer {
        interval: root.on || root.real <= root.held + 1 ? 5000 : 20000
        repeat: true
        running: root.settled && root.onBattery && (root.on || root.real <= 30)
        triggeredOnStart: true
        onTriggered: reader.look()
        onRunningChanged: {
            if (!running && !root.on) {
                root.estimate = null;
                root.seconds = -1;
            }
        }
    }

    Process {
        id: reader

        function look(): void {
            reader.running = true;
        }

        command: ["sh", "-c", 'cat "$1"/BAT*/uevent 2>/dev/null', "sh", Quickshell.env("MUDA_POWER_SUPPLY") || "/sys/class/power_supply"]
        stdout: StdioCollector {
            onStreamFinished: {
                const said = R.read(text);
                root.beSure(said.discharging);
                root.sample(Date.now(), said);
            }
        }
    }

    Kept {
        id: kept

        name: "reserve"
        folder: Paths.state
        onRead: {
            if (!kept.settled)
                Qt.callLater(root.arrive);
        }
    }
}
