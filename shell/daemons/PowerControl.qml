pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.UPower
import Quickshell.Wayland
import Caelestia.Config
import Caelestia.Services
import Caelestia.State
import qs.components.misc
import qs.services

// Buttons, lid, battery saver, and the way into sleep and back
Scope {
    id: root

    Component.onCompleted: Power.takeOver()

    // Only while we run; without us logind acts on the buttons as before
    Binding {
        target: PowerManager
        property: "handleButtons"
        value: true
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "powerButton"
        description: "Power button of the computer"
        onPressed: root.button("powerButton")
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "sleepButton"
        description: "Sleep button of the computer or keyboard"
        onPressed: root.button("sleepButton")
    }

    function button(key: string): void {
        // The press that woke the machine must not send it back to sleep
        if (justWoke.running)
            return;
        if (screensOff)
            wake();
        else
            Power.act(Power.plan[key], true);
    }

    // Lid

    readonly property bool lidAlone: PowerManager.lidClosed && !Quickshell.screens.some(s => !/^(eDP|LVDS|DSI)/.test(s.name))

    onLidAloneChanged: {
        if (lidAlone)
            lidTimer.start();
        else
            wake();
    }

    Timer {
        id: lidTimer

        // A screen that is only changing its mode is gone for a moment
        interval: justWoke.running ? 30000 : 1500
        onTriggered: {
            if (root.lidAlone)
                Power.act(Power.plan.lidClosed, false);
        }
    }

    // Screens off by a button or the lid, until somebody is there again

    property bool screensOff: false

    function wake(): void {
        screensOff = false;
        Power.screens(true);
    }

    Connections {
        function onScreenOffAsked(): void {
            root.screensOff = true;
            Power.screens(false);
        }

        target: Power
    }

    IdleMonitor {
        enabled: root.screensOff
        respectInhibitors: false
        timeout: 1
        onIsIdleChanged: {
            if (!isIdle && root.screensOff)
                root.wake();
        }
    }

    // Sleep: logind waits until the lock covers every screen

    readonly property bool lockFirst: GlobalConfig.general.idle.lockBeforeSleep && GlobalConfig.lock.enabled
    property bool sleeping: false

    Binding {
        target: PowerManager
        property: "delaySleep"
        value: root.lockFirst && !(root.sleeping && SessionManager.secure)
    }

    Connections {
        function onAboutToSleep(): void {
            root.sleeping = true;
            if (root.lockFirst)
                SessionManager.lockRequested();
        }

        function onResumed(): void {
            root.sleeping = false;
            justWoke.restart();
            root.wake();
            if (root.lidAlone)
                lidTimer.restart();
        }

        function onSleepRefused(): void {
            // Something holds it awake: at least lock and darken
            if (root.lidAlone) {
                SessionManager.lockRequested();
                Power.screenOffAsked();
            }
        }

        target: SessionManager
    }

    Timer {
        id: justWoke

        interval: 3000
    }

    // Battery saver below N %: goes back by itself, unless changed by hand meanwhile

    readonly property bool known: Power.hasProfiles && Power.hasBattery
    readonly property bool low: Power.onBattery && Power.saverBelow > 0 && Power.percent <= Power.saverBelow

    onKnownChanged: saver()
    onLowChanged: saver()

    function saver(): void {
        if (!known)
            return;
        const before = RuntimeState.profileBeforeSaver;
        if (low && PowerProfiles.profile !== PowerProfile.PowerSaver) {
            RuntimeState.profileBeforeSaver = PowerProfiles.profile;
            PowerProfiles.profile = PowerProfile.PowerSaver;
        } else if (!low && before >= 0) {
            if (PowerProfiles.profile === PowerProfile.PowerSaver)
                PowerProfiles.profile = before;
            RuntimeState.profileBeforeSaver = -1;
        }
    }
}
