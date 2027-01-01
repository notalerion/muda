pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.Config
import Caelestia.Services
import qs.components.misc
import qs.services

// What happens after a time without input: the times of Power.plan, and entries with
// commands of their own in general.idle.timeouts
Scope {
    id: root

    property bool restarting: false
    readonly property bool enabled: {
        if (restarting || (Power.awake && Power.awakeScreen) || Power.mediaPlaying || Power.idleBlocked || Power.recording)
            return false;
        if (GlobalConfig.general.idle.inhibitWhenCharging && !Power.onBattery)
            return false;
        return true;
    }

    function handleIdleAction(action: var): void {
        if (!action)
            return;

        if (action === "lock")
            SessionManager.lockRequested();
        else if (action === "unlock")
            SessionManager.unlockRequested();
        else if (typeof action === "string")
            Hypr.dispatch(["dpms off", "dpms on"].includes(action) ? `hl.dsp.dpms({ action = "${action === "dpms off" ? "disable" : "enable"}" })` : action);
        else if (!SessionManager.exec(action))
            Quickshell.execDetached(action);
    }

    // Woken up without anybody there: count from the start, or it stays on for ever
    Connections {
        function onResumed(): void {
            root.restarting = true;
            Qt.callLater(() => root.restarting = false);
        }

        target: SessionManager
    }

    Step {
        id: dim

        step: "dim"
    }

    Dim {
        active: dim.isIdle
    }

    Binding {
        target: Power
        property: "dimmed"
        value: dim.isIdle
    }

    Step {
        step: "screenOff"
        onIsIdleChanged: {
            if (!Power.dark)
                Power.screens(!isIdle);
        }
    }

    Step {
        step: "lock"
        onIsIdleChanged: {
            if (isIdle)
                SessionManager.lockRequested();
        }
    }

    Step {
        step: "sleep"
        able: Power.canSuspend && !Power.awake && !Power.sleepBlocked
        onIsIdleChanged: {
            if (isIdle)
                Power.act("sleep", false);
        }
    }

    Step {
        // Later than sleep: the machine does it out of sleep, see Power.act
        step: "hibernate"
        able: Power.canHibernate && !Power.awake && !Power.sleepBlocked && !(Power.canSuspend && Power.plan.sleep > 0 && Power.plan.sleep < Power.plan.hibernate)
        onIsIdleChanged: {
            if (isIdle)
                Power.act("hibernate", false);
        }
    }

    property bool lookingWhoHolds: false

    function lookWhoHolds(on: bool): void {
        if (root.lookingWhoHolds === on)
            return;
        root.lookingWhoHolds = on;
        Power.holdReasons(on);
    }

    IdleClock {
        id: leftAlone

        readonly property int longAfterSleep: Math.max(3600, Power.plan.sleep + 60)

        wanted: Power.onBattery && Power.canSuspend && Power.plan.sleep > 0 && !Power.awake && !Power.recording
        wait: longAfterSleep
        respectInhibitors: false
        onIsIdleChanged: root.lookWhoHolds(isIdle)
    }

    IdleMonitor {
        id: heldByNoWindow

        enabled: leftAlone.isIdle
        timeout: 60
        respectInhibitors: true
    }

    IdleClock {
        wanted: leftAlone.wanted
        wait: leftAlone.longAfterSleep + 90
        respectInhibitors: false
        onIsIdleChanged: {
            if (!isIdle)
                return;
            Power.tellHeld(!heldByNoWindow.isIdle);
            root.lookWhoHolds(false);
        }
    }

    component Step: IdleClock {
        required property string step
        property bool able: true

        wanted: root.enabled && able && Power.plan[step] > 0
        wait: Power.plan[step]
        respectInhibitors: true
    }

    Variants {
        model: GlobalConfig.general.idle.timeouts.values.filter(t => !Power.stepOf(t.idleAction))

        IdleClock {
            required property var modelData

            wanted: root.enabled && !Power.awake && (modelData.enabled ?? true) && !(modelData.inhibitWhenAudio && Players.list.some(p => p.isPlaying)) && !(modelData.inhibitWhenCharging && !Power.onBattery)
            wait: modelData.timeout
            respectInhibitors: modelData.respectInhibitors ?? true
            onIsIdleChanged: root.handleIdleAction(isIdle ? modelData.idleAction : modelData.returnAction)
        }
    }
}
