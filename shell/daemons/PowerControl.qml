pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.Config
import Caelestia.Services
import Caelestia.State
import qs.components.misc
import qs.services

// Buttons, lid, and the way into sleep and back
Scope {
    id: root

    Component.onCompleted: {
        Power.takeOver();
        root.wake();
    }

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

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "screenOff"
        description: "Screen off, until a key or the pointer"
        onPressed: Power.act("screenOff", true)
    }

    function button(key: string): void {
        // The press that woke the machine must not send it back to sleep
        if (justWoke.running)
            return;
        if (Power.dark)
            wake();
        else
            Power.act(Power.plan[key], true);
    }

    // Lid

    readonly property bool lidAlone: Power.lidAlone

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
                Power.lidShut();
        }
    }

    // Screens off by a button or the lid, until somebody is there again

    function wake(): void {
        Power.darken(false);
    }

    Connections {
        function onScreenOffAsked(): void {
            Power.darken(true);
            wakeUnlessRested.restart();
        }

        target: Power
    }

    Connections {
        function onTold(topic: string, text: string): void {
            if (topic === "event" && text === "screens.woken")
                root.wake();
        }

        target: Hypr
    }

    IdleMonitor {
        id: rested

        enabled: Power.dark
        respectInhibitors: false
        timeout: 1
        onIsIdleChanged: {
            if (!isIdle && Power.dark)
                root.wake();
        }
    }

    Timer {
        id: wakeUnlessRested

        interval: 2000
        onTriggered: {
            if (Power.dark && !rested.isIdle)
                root.wake();
        }
    }

    // Sleep: logind waits until the lock covers every screen

    readonly property bool lockFirst: GlobalConfig.general.idle.lockBeforeSleep && GlobalConfig.lock.enabled
    property bool sleeping: false

    Binding {
        target: PowerManager
        property: "delaySleep"
        value: Recording.unfinished || (root.lockFirst && !(root.sleeping && SessionManager.secure))
    }

    Connections {
        function onAboutToSleep(): void {
            root.sleeping = true;
            Recording.end();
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
}
