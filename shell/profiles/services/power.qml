pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.UPower
import qs.services

QtObject {
    id: root

    property bool active: false
    // hardware.qml. A computer with fan modes of its own is set there, both at once
    property var fans: null
    property var tr: text => text
    readonly property bool ownModes: root.fans?.fans.own === true

    readonly property bool hasBattery: root.active ? Power.hasBattery : false
    readonly property int batteryPercent: root.active ? Power.percent : 100
    readonly property bool charging: root.active ? !UPower.onBattery : false
    // Seconds until empty or full, 0: not known
    readonly property real secondsLeft: root.active ? Reserve.secondsLeft : 0
    // Backup power: on, minutes, shortText, leftText, urgent, ending, part, realPercent, held, enabled, showReal, togglePanel(screen)... (services/Reserve.qml)
    readonly property var reserve: root.active && root.hasBattery ? Reserve : null

    // Power mode
    readonly property bool hasProfiles: root.active && (Power.hasProfiles || root.ownModes)
    readonly property bool hasPerformanceProfile: root.active ? (Power.hasProfiles && PowerProfiles.hasPerformanceProfile) || (root.ownModes && root.fans.fans.modes.includes("performance")) : false
    readonly property string profile: {
        // Without the daemon PowerProfiles reads as power saver
        if (!root.hasProfiles)
            return "balanced";
        if (root.ownModes && root.fans.fans.mode !== "")
            return root.fans.fans.mode === "quiet" ? "power-saver" : root.fans.fans.mode;
        if (!Power.hasProfiles)
            return "balanced";
        switch (PowerProfiles.profile) {
        case PowerProfile.PowerSaver:
            return "power-saver";
        case PowerProfile.Performance:
            return "performance";
        default:
            return "balanced";
        }
    }
    // Energy saver (services/Saver.qml): more than the power mode. Below this many percent by itself; 0 never, 100 without the charger
    readonly property bool hasSaver: Saver.available
    readonly property bool saver: Saver.on
    readonly property int saverBelow: Power.saverBelow

    // Seconds (0 never): dim, screenOff, lock, sleep, hibernate. Actions: powerButton,
    // sleepButton, lidClosed = nothing, screenOff, lock, sleep, hibernate or shutdown
    readonly property var plans: Power.plans
    readonly property bool canSuspend: Power.canSuspend
    readonly property bool canHibernate: Power.canHibernate
    readonly property bool hasLid: Power.hasLid

    // Keep awake. awakeUntil: ms since 1970, 0 is until switched off
    readonly property bool awake: Power.awake
    readonly property real awakeUntil: Power.awakeUntil
    // [{ kind: user, program, media, window or app, name, detail }]; windows only between holdReasons(true) and (false)
    readonly property var awakeReasons: Power.awakeReasons

    // Asked for by hand, not because of a program
    readonly property bool awakeByHand: Power.byHand
    readonly property string awakeProgram: Power.awakeProgram
    // Whole minutes left, -1: no end. awakeLeft says it short: "42m", "1:05", ""
    readonly property int awakeMinutes: Power.awakeMinutes
    readonly property string awakeLeft: root.shortTime(root.awakeMinutes)
    // Settings. floor: ends at this battery level; programs: names that keep it awake while they run
    readonly property bool awakeScreen: Power.awakeScreen
    readonly property bool awakeLid: Power.awakeLid
    readonly property int awakeFloor: Power.awakeFloor
    readonly property var awakePrograms: Power.awakePrograms
    // Programs with a window, to choose from; read at holdReasons(true)
    readonly property var openPrograms: Power.openPrograms

    readonly property PowerChoices choices: PowerChoices {
        power: root
        tr: root.tr
    }

    function shortTime(minutes) {
        if (minutes < 0)
            return "";
        return minutes < 60 ? `${minutes}m` : `${Math.floor(minutes / 60)}:${String(minutes % 60).padStart(2, "0")}`;
    }

    // key: screen, lid, floor or programs (names with commas)
    function setAwake(key, value) {
        Power.setAwake(key, value);
    }

    // "18:30"; false when it is no time
    function keepAwakeUntil(time) {
        return Power.keepAwakeUntil(time);
    }

    function setProfile(nextProfile) {
        if (root.ownModes) {
            root.fans.setFanMode(({ "power-saver": "quiet", performance: "performance" })[nextProfile] ?? "balanced");
            return;
        }
        if (!Power.hasProfiles)
            return;
        if (nextProfile === "power-saver")
            PowerProfiles.profile = PowerProfile.PowerSaver;
        else if (nextProfile === "performance")
            PowerProfiles.profile = PowerProfile.Performance;
        else
            PowerProfiles.profile = PowerProfile.Balanced;
    }

    function setSaver(on) {
        Saver.set(on);
    }

    function setSaverBelow(percent) {
        Power.setSaverBelow(percent);
    }

    // source: "ac" or "battery"
    function setPlan(source, key, value) {
        Power.setPlan(source, key, value);
    }

    // Minutes; 0: until switched off, -1: off
    function keepAwake(minutes) {
        Power.keepAwake(minutes);
    }

    function holdReasons(on) {
        Power.holdReasons(on);
    }
}
