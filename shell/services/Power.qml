pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.UPower
import Caelestia.Config
import Caelestia.Services
import Caelestia.State
import qs.services

// Sleep, screen off, buttons, lid and keep awake: the settings and what is true now.
// The daemons IdleMonitors and PowerControl act on it; every style shows it.
Singleton {
    id: root

    readonly property bool hasBattery: UPower.displayDevice.isLaptopBattery
    readonly property bool onBattery: hasBattery && UPower.onBattery
    readonly property int percent: Math.round(UPower.displayDevice.percentage * 100)
    readonly property bool canSuspend: PowerManager.canSuspend
    readonly property bool canHibernate: PowerManager.canHibernate
    readonly property bool hasLid: PowerManager.hasLid
    readonly property bool hasProfiles: PowerManager.hasProfiles

    // Settings

    readonly property list<string> times: ["dim", "screenOff", "lock", "sleep", "hibernate"]
    readonly property list<string> buttons: ["powerButton", "sleepButton", "lidClosed"]
    readonly property list<string> actions: ["nothing", "screenOff", "lock", "sleep", "hibernate", "shutdown"]
    readonly property var plans: ({
            ac: read(GlobalConfig.general.power.ac),
            battery: read(GlobalConfig.general.power.battery)
        })
    readonly property var plan: onBattery ? plans.battery : plans.ac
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

    // Keep awake: asked for by hand, for a time or until switched off

    readonly property bool awake: RuntimeState.inhibitIdle
    readonly property real awakeUntil: awake ? RuntimeState.inhibitIdleUntil : 0

    function keepAwake(minutes: real): void {
        RuntimeState.inhibitIdleUntil = minutes > 0 ? Date.now() + minutes * 60000 : 0;
        RuntimeState.inhibitIdle = minutes >= 0;
    }

    function checkAwake(): void {
        if (awakeUntil > 0 && awakeUntil <= Date.now())
            keepAwake(-1);
        else if (awakeUntil > 0)
            awakeTimer.restart();
    }

    onAwakeUntilChanged: checkAwake()

    Timer {
        id: awakeTimer

        // One long wait would not fit in an int after 24 days
        interval: Math.max(200, Math.min(86400000, root.awakeUntil - Date.now()))
        running: root.awakeUntil > 0
        onTriggered: root.checkAwake()
    }

    // The clock went on while the machine slept, the timer did not
    Connections {
        function onResumed(): void {
            root.checkAwake();
        }

        target: SessionManager
    }

    // Who else keeps it awake. The compositor knows about windows but does not tell, so
    // they are only looked up while somebody shows them: holdReasons(true)

    readonly property bool mediaPlaying: GlobalConfig.general.idle.inhibitWhenAudio && Players.list.some(p => p.isPlaying)
    readonly property bool idleBlocked: PowerManager.inhibitors.some(i => i.idle)
    readonly property bool sleepBlocked: PowerManager.inhibitors.some(i => i.sleep)
    property int reasonHolders: 0

    readonly property var awakeReasons: {
        const out = [];
        if (awake)
            out.push({
                kind: "user",
                name: "",
                detail: ""
            });
        if (mediaPlaying)
            for (const p of Players.list.filter(p => p.isPlaying))
                out.push({
                    kind: "media",
                    name: String(Players.getIdentity(p) ?? ""),
                    detail: String(p.trackTitle ?? "")
                });
        if (reasonHolders > 0)
            for (const t of Hyprland.toplevels.values.filter(t => t.lastIpcObject?.inhibitingIdle))
                out.push({
                    kind: "window",
                    name: String(t.lastIpcObject.class ?? ""),
                    detail: String(t.title ?? "")
                });
        for (const i of PowerManager.inhibitors)
            out.push({
                kind: "app",
                name: i.who,
                detail: i.why
            });
        return out;
    }

    function holdReasons(on: bool): void {
        reasonHolders = Math.max(0, reasonHolders + (on ? 1 : -1));
        if (on)
            PowerManager.refresh();
    }

    Timer {
        interval: 2000
        running: root.reasonHolders > 0
        repeat: true
        triggeredOnStart: true
        onTriggered: Hyprland.refreshToplevels()
    }

    // Doing it

    function screens(on: bool): void {
        Hypr.dispatch(`hl.dsp.dpms({ action = "${on ? "enable" : "disable"}" })`);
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
            if (plan.hibernate > 0 && canHibernate)
                SessionManager.suspendThenHibernate(asked);
            else
                SessionManager.suspend(asked);
            break;
        case "hibernate":
            SessionManager.hibernate(asked);
            break;
        case "shutdown":
            SessionManager.poweroff();
            break;
        }
    }
}
