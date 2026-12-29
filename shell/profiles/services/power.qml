pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.UPower
import qs.services

QtObject {
    id: root

    property bool active: false

    readonly property bool hasBattery: root.active ? Power.hasBattery : false
    readonly property int batteryPercent: root.active ? Power.percent : 100
    readonly property bool charging: root.active ? !UPower.onBattery : false
    // Seconds until empty or full, 0: not known
    readonly property real secondsLeft: root.active ? (root.charging ? UPower.displayDevice.timeToFull : UPower.displayDevice.timeToEmpty) : 0

    // Power mode
    readonly property bool hasProfiles: root.active && Power.hasProfiles
    readonly property bool hasPerformanceProfile: root.active ? Boolean(PowerProfiles.hasPerformanceProfile) : false
    readonly property string profile: {
        // Without the daemon PowerProfiles reads as power saver
        if (!root.hasProfiles)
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
    // [{ kind: user, media, window or app, name, detail }]; windows only between holdReasons(true) and (false)
    readonly property var awakeReasons: Power.awakeReasons

    function setProfile(nextProfile) {
        if (nextProfile === "power-saver")
            PowerProfiles.profile = PowerProfile.PowerSaver;
        else if (nextProfile === "performance")
            PowerProfiles.profile = PowerProfile.Performance;
        else
            PowerProfiles.profile = PowerProfile.Balanced;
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
