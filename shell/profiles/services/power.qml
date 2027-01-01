pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.UPower
import qs.services

QtObject {
    id: root

    property var fans: null
    property var clock: null
    onFansChanged: Power.hardware = root.fans

    readonly property bool hasBattery: Power.hasBattery
    readonly property int batteryPercent: Power.percent
    readonly property bool charging: !UPower.onBattery
    readonly property bool low: !root.charging && root.batteryPercent < 15
    // Seconds until empty or full, 0: not known
    readonly property real secondsLeft: Reserve.secondsLeft
    // The same short, "2:10", or "" when it is not known
    readonly property string leftText: Power.shortTime(Math.round(root.secondsLeft / 60) || -1)
    // Backup power: on, minutes, shortText, leftText, urgent, ending, part, realPercent, held, enabled, showReal, togglePanel(screen)... (services/Reserve.qml)
    readonly property var reserve: root.hasBattery ? Reserve : null

    // Power mode
    readonly property bool hasProfiles: Power.hasModes
    readonly property bool hasPerformanceProfile: Power.canPerform
    readonly property string profile: Power.mode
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
    // [{ kind: user, program, media, window or app, name, detail, since, cookie, passed, player }]; in words: choices.holders. Windows only between holdReasons(true) and (false)
    readonly property var awakeReasons: Power.awakeReasons

    // Asked for by hand, not because of a program
    readonly property bool awakeByHand: Power.byHand
    readonly property string awakeProgram: Power.awakeProgram
    // Whole minutes left, -1: no end. awakeLeft says it short: "42m", "1:05", ""
    readonly property int awakeMinutes: Power.awakeMinutes
    readonly property string awakeLeft: Power.awakeLeft
    // Settings. floor: ends at this battery level; programs: names that keep it awake while they run
    readonly property bool awakeScreen: Power.awakeScreen
    readonly property bool awakeLid: Power.awakeLid
    readonly property int awakeFloor: Power.awakeFloor
    readonly property var awakePrograms: Power.awakePrograms
    // Programs with a window, to choose from; read at holdReasons(true)
    readonly property var openPrograms: Power.openPrograms

    // Shut down or sleep later: on, status, left, what, actions, choices(), chosen, choose(value), chooseTime("23:30"), chooseWhat(what), cancel()... (services/Later.qml)
    readonly property var later: Later

    readonly property PowerChoices choices: PowerChoices {
        power: root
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
        Power.setMode(nextProfile);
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

    // Sleep all the same, until the program takes its request back
    function passOver(cookie, on) {
        Power.passOver(cookie, on);
    }

    function holdReasons(on) {
        Power.holdReasons(on);
    }
}
