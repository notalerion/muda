pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.UPower
import Caelestia.Models
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import Caelestia.State
import qs.profiles.services
import qs.services
import qs.utils

// Sleep, screen off, buttons, lid and keep awake: the settings and what is true now.
// The daemons IdleMonitors and PowerControl act on it; every style shows it.
Singleton {
    id: root

    readonly property bool hasBattery: UPower.displayDevice.isLaptopBattery
    readonly property bool onBattery: hasBattery && UPower.onBattery
    readonly property bool charging: !UPower.onBattery
    readonly property bool low: !root.charging && root.batteryPercent < 15
    // Seconds until empty or full, 0: not known; leftText says it short, "2:10" or ""
    readonly property real secondsLeft: Reserve.secondsLeft
    readonly property string leftText: root.shortTime(Math.round(root.secondsLeft / 60) || -1)
    // The battery itself, which may also wait at its limit with the cable in
    readonly property bool filling: [UPowerDeviceState.Charging, UPowerDeviceState.FullyCharged, UPowerDeviceState.PendingCharge].includes(UPower.displayDevice.state)
    // As everybody shows it, without the backup power; realPercent is what the battery has (Reserve.qml)
    readonly property int batteryPercent: Reserve.percent
    readonly property int realPercent: Reserve.realPercent
    readonly property bool canSuspend: PowerManager.canSuspend
    readonly property bool canHibernate: PowerManager.canHibernate
    readonly property bool hasLid: PowerManager.hasLid
    // PowerProfiles stands still until power-profiles-daemon answers, at a first start 25 s: touch it only while this is true
    // https://github.com/quickshell-mirror/quickshell/blob/v0.3.2/src/services/upower/powerprofiles.cpp#L74
    property bool daemonRuns: false

    readonly property BusWatch profilesWatch: BusWatch {
        service: "org.freedesktop.UPower.PowerProfiles"
        onRunningChanged: root.daemonRuns = running
    }

    readonly property Process profilesStart: Process {
        running: true
        command: ["sh", "-c", 'ask() { busctl --system --quiet call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus "$@"; }; ask StartServiceByName su "$1" 0 || ask GetNameOwner s "$1"', "sh", root.profilesWatch.service]
        onExited: code => {
            if (code === 0)
                root.daemonRuns = true;
        }
    }

    // hardware.qml. A computer with fan modes of its own is set there too
    property var hardware: null
    readonly property bool ownModes: Boolean(root.hardware?.fans?.own)
    readonly property bool hasProfiles: root.daemonRuns || root.ownModes
    readonly property bool hasPerformanceProfile: (root.daemonRuns && PowerProfiles.hasPerformanceProfile) || (root.ownModes && root.hardware.fans.modes.includes("performance"))
    // power-saver, balanced or performance
    readonly property string profile: {
        const own = root.ownModes ? root.hardware.fans.mode : "";
        if (own !== "")
            return own === "quiet" ? "power-saver" : own;
        return root.daemonRuns ? root.modeOf(PowerProfiles.profile) : "balanced";
    }

    readonly property var modeWay: root.hasProfiles ? { mode: { now: () => root.profile, set: mode => root.setProfile(mode) } } : ({})

    function modeOf(profile: int): string {
        return profile === PowerProfile.PowerSaver ? "power-saver" : profile === PowerProfile.Performance ? "performance" : "balanced";
    }

    function setProfile(mode: string): void {
        if (mode === "performance" && !root.hasPerformanceProfile)
            return;
        if (root.ownModes)
            root.hardware.setFanMode(mode === "power-saver" ? "quiet" : mode);
        if (root.daemonRuns)
            PowerProfiles.profile = mode === "power-saver" ? PowerProfile.PowerSaver : mode === "performance" ? PowerProfile.Performance : PowerProfile.Balanced;
    }

    // What a style reads beside this: Reserve.qml, Saver.qml, Later.qml, and the words for it all
    readonly property var reserve: root.hasBattery ? Reserve : null
    readonly property bool hasSaver: Saver.available
    readonly property bool saver: Saver.on
    readonly property var later: Later
    property var clock: null
    readonly property PowerChoices choices: PowerChoices {
        power: root
    }

    function setSaver(on: bool): void {
        Saver.set(on);
    }

    // Settings

    readonly property list<string> times: ["dim", "screenOff", "lock", "sleep", "hibernate"]
    readonly property list<string> buttons: ["powerButton", "sleepButton", "lidClosed"]
    readonly property list<string> actions: ["nothing", "screenOff", "lock", "sleep", "hibernate", "shutdown"]
    readonly property var plans: ({
            ac: read(GlobalConfig.general.power.ac),
            battery: read(GlobalConfig.general.power.battery)
        })
    readonly property var plan: onBattery ? plans.battery : plans.ac
    // Below this many percent the energy saver comes by itself; 0 never, 100 without the charger
    readonly property int saverBelow: GlobalConfig.general.power.saverBelow

    function read(node: var): var {
        const out = {};
        for (const key of times)
            out[key] = node[key] > 0 ? Math.max(60, node[key]) : 0;
        for (const key of buttons)
            out[key] = actions.includes(node[key]) ? node[key] : "nothing";
        return out;
    }

    function setPlan(source: string, key: string, value: var): void {
        const node = source === "battery" ? GlobalConfig.general.power.battery : GlobalConfig.general.power.ac;
        if (times.includes(key))
            node[key] = value > 0 ? Math.max(60, Math.round(value)) : 0;
        else if (buttons.includes(key) && actions.includes(value))
            node[key] = value;
    }

    function setSaverBelow(percent: int): void {
        GlobalConfig.general.power.saverBelow = Math.max(0, Math.min(100, percent));
    }

    // An own idle.timeouts list from before: its times count for both sources, once. The list
    // stays as it is, so an older release still finds it. Entries with other commands go on
    // running from there (IdleMonitors).
    function stepOf(action: var): string {
        const text = (typeof action === "string" ? action : [...(action ?? [])].join(" ")).toLowerCase().replace(/^(systemctl|loginctl) /, "").replace(/[-_]/g, "");
        return ({
                lock: "lock",
                "dpms off": "screenOff",
                suspend: "sleep",
                suspendthenhibernate: "sleep",
                hibernate: "hibernate"
            })[text] ?? "";
    }

    function takeOver(): void {
        const power = GlobalConfig.general.power;
        if (power.version >= 1)
            return;
        const old = GlobalConfig.general.idle.timeouts.values.filter(t => stepOf(t.idleAction));
        const shipped = {
            lock: 180,
            screenOff: 300,
            sleep: 600
        };
        const own = old.length !== 3 || old.some(t => !t.enabled || shipped[stepOf(t.idleAction)] !== t.timeout);
        if (own) {
            for (const source of ["ac", "battery"]) {
                for (const key of ["lock", "screenOff", "sleep", "hibernate"]) {
                    const entry = old.find(t => stepOf(t.idleAction) === key);
                    const off = !entry?.enabled || (source === "ac" && entry.inhibitWhenCharging);
                    setPlan(source, key, off ? 0 : entry.timeout);
                }
            }
        }
        power.version = 1;
    }

    // Keep awake: asked for by hand (until off, for a time, until a clock time), or because a program
    // from a list runs. Sleeping stops either way; the screen goes on being dimmed, darkened and
    // locked as set, unless it has to stay on too

    readonly property bool awakeByHand: RuntimeState.inhibitIdle
    readonly property bool awake: awakeByHand || awakeProgram !== ""
    readonly property real awakeUntil: awakeByHand ? RuntimeState.inhibitIdleUntil : 0
    // Whole minutes left, -1 without an end. Changes once a minute
    property int awakeMinutes: -1
    readonly property string awakeLeft: shortTime(awakeMinutes)

    function shortTime(minutes: int): string {
        if (minutes < 0)
            return "";
        return minutes < 60 ? `${minutes}m` : `${Math.floor(minutes / 60)}:${String(minutes % 60).padStart(2, "0")}`;
    }

    // The program of the list that runs; one the user has overruled counts again after it has ended
    readonly property string awakeProgram: runningProgram !== passedOver && !tooLow ? runningProgram : ""
    property string runningProgram: ""
    property string passedOver: ""

    // Settings, in keep-awake.json
    readonly property bool awakeScreen: stored.screen !== false
    readonly property bool awakeLid: stored.lid === true
    readonly property int awakeFloor: Math.max(10, Math.min(50, Math.round(Number(stored.floor)) || 15))
    readonly property var awakePrograms: Array.isArray(stored.programs) ? programNames(stored.programs.join(",")) : []
    readonly property alias stored: awakeFile.stored

    readonly property bool tooLow: Charge.falling && batteryPercent <= awakeFloor

    // As pgrep knows them: at most 15 characters, nothing that reads as an option or a pattern
    function programNames(text: string): list<string> {
        const names = text.split(/[,\s]+/).map(n => n.slice(0, 15)).filter(n => /^[A-Za-z0-9][A-Za-z0-9._+-]*$/.test(n));
        return [...new Set(names)].slice(0, 20);
    }

    // screen, lid, floor or programs
    function setAwake(key: string, value: var): void {
        awakeFile.change({
            [key]: key === "programs" ? [...programNames(String(value))] : value
        });
    }

    Kept {
        id: awakeFile

        name: "keep-awake"
        folder: Paths.state
    }

    // Minutes; 0: until switched off, -1: off
    function keepAwake(minutes: real): void {
        if (minutes < 0)
            passedOver = runningProgram;
        else if (tooLow)
            return tellLow();
        RuntimeState.inhibitIdleUntil = minutes > 0 ? Date.now() + minutes * 60000 : 0;
        RuntimeState.inhibitIdle = minutes >= 0;
        checkAwake();
    }

    // "18:30", today or tomorrow, in ms since 1970; 0 when it is no time
    function nextTime(time: string): real {
        const parts = /^([01]?\d|2[0-3]):([0-5]\d)$/.exec(time.trim());
        if (!parts)
            return 0;
        const end = new Date();
        end.setHours(Number(parts[1]), Number(parts[2]), 0, 0);
        if (end.getTime() <= Date.now())
            end.setDate(end.getDate() + 1);
        return end.getTime();
    }

    // False when it is no time
    function keepAwakeUntil(time: string): bool {
        const end = nextTime(time);
        if (end > 0)
            keepAwake((end - Date.now()) / 60000);
        return end > 0;
    }

    function checkAwake(): void {
        const left = awakeUntil - Date.now();
        if (awakeUntil > 0 && left <= 0)
            RuntimeState.inhibitIdle = false;
        awakeTimer.stop();
        awakeMinutes = awakeUntil > 0 ? awakeTimer.wait(left) : -1;
    }

    function tellLow(): void {
        notices.tell(Tr.tr("Keep awake is off"), Tr.tr("The battery is at %1%. Below %2% this computer may sleep again.").arg(batteryPercent).arg(awakeFloor), "battery-low");
    }

    Notices {
        id: notices

        app: Tr.tr("Power")
    }

    onAwakeUntilChanged: checkAwake()
    onTooLowChanged: {
        if (!tooLow || (!awakeByHand && runningProgram === ""))
            return;
        RuntimeState.inhibitIdle = false;
        tellLow();
    }

    MinuteTimer {
        id: awakeTimer

        onTriggered: root.checkAwake()
    }

    // The clock went on while the machine slept, the timer did not
    Connections {
        function onResumed(): void {
            root.checkAwake();
        }

        target: SessionManager
    }

    Binding {
        target: PowerManager
        property: "locked"
        value: SessionManager.locked
    }

    // At once when the list changes, after its command has followed
    onAwakeProgramsChanged: {
        if (awakePrograms.length > 0)
            root.lookForPrograms();
    }

    // Nothing runs without a list
    Timer {
        interval: 20000
        running: root.awakePrograms.length > 0
        repeat: true
        onTriggered: root.lookForPrograms()
        onRunningChanged: {
            if (!running)
                root.runningProgram = root.passedOver = "";
        }
    }

    function lookForPrograms(): void {
        const names = root.awakePrograms.map(n => n.replace(/[.+]/g, "\\$&")).join("|");
        programLook.call(["-xl", "--", `(${names})`], said => {
            const there = said.text.split("\n").map(line => line.slice(line.indexOf(" ") + 1));
            const name = root.awakePrograms.find(n => there.includes(n)) ?? "";
            root.runningProgram = name;
            if (root.passedOver !== name)
                root.passedOver = "";
        });
    }

    HelperProcess {
        id: programLook

        script: "pgrep"
        text: true
    }

    // logind keeps everybody from putting the machine to sleep. `cat` waits on a pipe that only we hold
    // open: however the shell ends, cat ends, and the block with it.
    // Closing the lid lets go, unless it is to stay awake with the lid closed too
    readonly property bool lidAlone: PowerManager.lidClosed && !Quickshell.screens.some(s => !/^(eDP|LVDS|DSI)/.test(s.name))
    readonly property bool holding: (awake && !(lidAlone && !awakeLid)) || (Later.on && !lidAlone && !tooLow && !lettingGo.running)
    // With the process: another account's Muda may hold one too, and that one does not go when we let go
    readonly property string blockName: `muda ${Quickshell.processId}`
    readonly property bool held: PowerManager.inhibitors.some(i => i.who === root.blockName)

    Instantiator {
        model: root.holding ? [root.awake && root.awakeScreen ? "sleep:idle" : "sleep"] : []

        delegate: Process {
            required property string modelData

            running: true
            stdinEnabled: true
            command: ["systemd-inhibit", "--no-ask-password", `--what=${modelData}`, `--who=${root.blockName}`, "--why=Keep awake", "--mode=block", "cat"]
            stderr: SplitParser {
                onRead: line => console.warn(`Keep awake: ${line}`)
            }
        }
    }

    // Sleep chosen by hand wins: first let go, or logind asks for a password
    property var waiting: null

    Timer {
        id: lettingGo

        interval: 10000
    }

    function letGo(then: var): void {
        lettingGo.restart();
        if (awake)
            keepAwake(-1);
        if (!held)
            return then();
        waiting = then;
    }

    onHeldChanged: {
        if (held)
            return;
        const then = waiting;
        waiting = null;
        then?.();
    }

    // A command of the session menu: ["suspend"], ["systemctl", "hibernate"], ["poweroff"]...
    function exec(command: list<string>): bool {
        const word = command.join(" ").trim().toLowerCase().replace(/^(systemctl|loginctl) /, "").replace(/[-_]/g, "");
        const ending = word === "terminateuser" ? "logout" : word;
        if (["poweroff", "reboot", "logout"].includes(ending)) {
            Leaving.leave(ending);
            return true;
        }
        if (word === "screenoff") {
            screenOffAsked();
            return true;
        }
        if (!/(suspend|hibernate)$/.test(word))
            return SessionManager.exec(command);
        letGo(() => {
            if (!SessionManager.exec(command))
                Quickshell.execDetached(command);
        });
        return true;
    }

    // What closing the lid does: awake with the lid closed too, it locks and darkens instead of sleeping
    function lidShut(): void {
        if (awake && awakeLid && !["nothing", "screenOff", "lock"].includes(plan.lidClosed)) {
            SessionManager.lockRequested();
            screenOffAsked();
        } else {
            act(plan.lidClosed, false);
        }
    }

    // Programs with a window, by the names the list wants. Looked up while a page shows them
    property list<string> openPrograms: []

    HelperProcess {
        id: openLook

        script: "ps"
        text: true
    }

    // Who else keeps it awake. The compositor knows about windows but does not tell, so
    // they are only looked up while somebody shows them: holdReasons(true)

    readonly property bool mediaPlaying: GlobalConfig.general.idle.inhibitWhenAudio && Players.list.some(p => p.isPlaying)
    readonly property bool idleBlocked: PowerManager.inhibitors.some(i => i.idle && !isPassed(i.cookie))
    readonly property bool sleepBlocked: PowerManager.inhibitors.some(i => i.sleep && !isPassed(i.cookie))
    // Cookies of requests the user passes over, each until the program takes it back
    property var passedHolds: []
    property int reasonHolders: 0

    readonly property var awakeReasons: {
        const reason = (kind, name = "", detail = "", more = {}) => Object.assign({
                kind,
                name: String(name ?? ""),
                detail: String(detail ?? "").replace(/\s+/g, " ").trim(),
                since: 0,
                cookie: 0,
                passed: false,
                player: null
            }, more);
        const windows = reasonHolders > 0 ? Object.values(Hypr.windowFacts).filter(fact => fact.ipc?.inhibitingIdle) : [];
        return [
            ...(awakeByHand ? [reason("user", "", "", { since: Math.max(0, RuntimeState.inhibitingIdleSince) })] : []),
            ...(Later.on ? [reason("later", Tr.tr("Switch off later"), Later.status)] : []),
            ...(recording ? [reason("recording", Tr.tr("Screen recorder"))] : []),
            ...(awakeProgram !== "" ? [reason("program", awakeProgram)] : []),
            ...(mediaPlaying ? Players.list.filter(p => p.isPlaying).map(p => reason("media", Players.getIdentity(p), p.trackTitle, { player: p.canPause ? p : null })) : []),
            ...windows.map(fact => reason("window", programName(fact.ipc.class), fact.ipc.title)),
            ...PowerManager.inhibitors.filter(i => i.who !== root.blockName).map(i => reason("app", programName(i.who), i.why, {
                    since: i.since ?? 0,
                    cookie: i.cookie ?? 0,
                    passed: isPassed(i.cookie)
                }))
        ];
    }

    function isPassed(cookie: var): bool {
        return cookie > 0 && passedHolds.includes(cookie);
    }

    function passOver(cookie: int, on: bool): void {
        const there = PowerManager.inhibitors.map(i => i.cookie);
        passedHolds = [...passedHolds.filter(c => c !== cookie && there.includes(c)), ...(on ? [cookie] : [])];
    }

    function programName(id: var): string {
        const word = String(id ?? "").split("/").pop();
        return ["", "muda"].includes(word.toLowerCase()) ? word : ProgramFiles.heuristicLookup(word)?.name || word;
    }

    readonly property bool recording: Recording.running && !tooLow

    function tellHeld(byUnnamedWindow: bool): void {
        const holders = awakeReasons.filter(r => !r.passed);
        const names = [...new Set(holders.map(r => r.name || Tr.tr("Unknown app")))];
        if (names.length === 0 && !byUnnamedWindow)
            return;
        const detail = holders.length === 1 ? holders[0].detail : "";
        const who = names.length > 0 ? names.slice(0, 3).join(", ") : Tr.tr("A window on this screen");
        notices.tell(Tr.tr("This computer does not fall asleep"), [Tr.tr("On battery, and kept awake by: %1").arg(who), detail].filter(Boolean).join("\n"), "battery-low");
    }

    function holdReasons(on: bool): void {
        reasonHolders = Math.max(0, reasonHolders + (on ? 1 : -1));
        if (on) {
            PowerManager.refresh();
            const windows = Object.values(Hypr.windowFacts).map(f => Math.floor(f.ipc?.pid ?? 1));
            openLook.call(["-o", "comm=", "-p", [1, ...windows].join(",")], said => {
                root.openPrograms = root.programNames(said.text).filter(n => !["systemd", "init", "bwrap", "qs", "quickshell"].includes(n)).sort();
            });
        }
    }

    Timer {
        interval: 2000
        running: root.reasonHolders > 0
        repeat: true
        triggeredOnStart: true
        onTriggered: Hyprland.refreshToplevels()
    }

    // Doing it

    property bool screensOn: true
    property bool dimmed: false

    function screens(on: bool): void {
        root.screensOn = on;
        Hypr.dispatch(`hl.dsp.dpms({ action = "${on ? "enable" : "disable"}" })`);
    }

    property bool dark: false

    function darken(on: bool): void {
        root.dark = on;
        root.screensOn = !on;
        Hypr.extras.message(`eval require("hyprland.dark").${on ? "enter" : "leave"}()`);
    }

    // What the machine cannot do becomes the next gentler thing
    function possible(action: string): string {
        if (action === "hibernate" && !canHibernate)
            action = "sleep";
        if (action === "sleep" && !canSuspend)
            action = "screenOff";
        return action;
    }

    signal screenOffAsked

    function sleep(how: string, asked: bool): void {
        if (asked)
            letGo(() => SessionManager[how](true));
        else
            SessionManager[how](false);
    }

    // asked: by hand, so logind may ask for a password when something blocks it
    function act(action: string, asked: bool): void {
        switch (possible(action)) {
        case "screenOff":
            screenOffAsked();
            break;
        case "lock":
            SessionManager.lockRequested();
            break;
        case "sleep":
            // With a time for hibernating too, the machine wakes up to do it after the
            // system's own delay (HibernateDelaySec)
            sleep(plan.hibernate > 0 && canHibernate ? "suspendThenHibernate" : "suspend", asked);
            break;
        case "hibernate":
            sleep("hibernate", asked);
            break;
        case "shutdown":
            Leaving.leave("poweroff", asked);
            break;
        }
    }
}
