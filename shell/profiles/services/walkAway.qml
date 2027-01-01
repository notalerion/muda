// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Dynamic lock of Windows, BlueProximity (asks for the signal strength again and again) and pam_usb (also unlocks).
// Locks when a phone or USB device the user chose is gone: only what was seen since the last unlock can go. It never unlocks.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.utils

Scope {
    id: root

    required property var bluetooth
    required property var session

    readonly property int graceSeconds: 20
    readonly property int warnedSeconds: 10

    // "phone:ADDRESS", "usb:VENDOR:PRODUCT:SERIAL" or "" for off
    readonly property string chosen: kept.values.thing
    readonly property string kind: root.chosen.split(":")[0]
    readonly property string chosenId: root.chosen.slice(root.kind.length + 1)
    readonly property bool locks: GlobalConfig.lock.enabled
    readonly property bool locked: SessionManager.locked
    property bool asleep: false
    property int pages: 0
    // [{ id, name }], null while it is not known
    property var usb: null

    readonly property var phone: root.kind === "phone" ? root.bluetooth.devices.find(d => d.id === root.chosenId && d.paired) ?? null : null
    readonly property bool canSee: root.kind === "phone" ? root.bluetooth.enabled && root.phone !== null : root.usb !== null
    readonly property bool here: root.kind === "phone" ? Boolean(root.phone?.connected) : Boolean(root.usb?.some(d => d.id === root.chosenId))
    // off, rest, blind, here or gone
    readonly property string sight: root.chosen === "" || !root.locks ? "off" : root.locked || root.asleep ? "rest" : !root.canSee ? "blind" : root.here ? "here" : "gone"

    readonly property bool counting: clock.running || root.warned
    readonly property bool radioOff: root.kind === "phone" && root.bluetooth.problem === "off"

    property string seen: ""
    property bool warned: false
    property string lostPhone: ""

    readonly property var choices: {
        const phones = root.bluetooth.devices.filter(d => d.paired && d.icon === "phone").map(d => ({ text: d.name || d.id, value: `phone:${d.id}` }));
        const plugged = (root.usb ?? []).map(d => ({ text: d.name, value: `usb:${d.id}` }));
        const there = [...phones, ...plugged];
        const missing = root.chosen !== "" && !there.some(c => c.value === root.chosen) ? [{ text: kept.values.name, value: root.chosen }] : [];
        return [{ text: Tr.tr("Off"), value: "" }, ...there, ...missing];
    }
    readonly property string rule: Tr.tr("Half a minute after it is gone this computer locks, also during a film or a call. A key or the mouse in the last ten seconds keeps it open. Coming back never unlocks.")
    readonly property string state: {
        if (!root.locks)
            return Tr.tr("The lock screen is switched off");
        if (root.sight === "here")
            return Tr.tr("It is here");
        if (root.sight === "gone")
            return root.kind === "phone" ? Tr.tr("Not connected, so nothing locks. Connect it under Bluetooth") : Tr.tr("Not plugged in, so nothing locks");
        if (root.sight === "blind")
            return root.kind !== "phone" ? Tr.tr("The USB devices cannot be read, so nothing locks") : root.bluetooth.problemText || Tr.tr("Not paired any more, so nothing locks");
        return Tr.tr("A phone on Bluetooth or a USB device you carry");
    }

    function choose(value: string): void {
        if (value === root.chosen)
            return;
        root.stay();
        root.lostPhone = "";
        kept.change({ thing: value, name: root.choices.find(c => c.value === value)?.text ?? "" });
    }

    // A page that shows the choices says so while it is there
    function hold(on: bool): void {
        root.pages = Math.max(0, root.pages + (on ? 1 : -1));
        if (on)
            root.readUsb();
    }

    function readUsb(): void {
        if (root.kind === "usb" || root.pages > 0)
            helper.call(["devices", "usb"], said => root.usb = said.ok ? said.devices : root.usb, null);
    }

    function judge(): void {
        if (root.sight === "gone" && root.seen === root.chosen) {
            if (!root.warned)
                clock.start();
            return;
        }
        if (root.sight === "blind" && root.counting && !root.radioOff)
            return;
        root.endCount();
        if (root.sight === "here") {
            root.seen = root.chosen;
            root.lostPhone = "";
        } else if (root.sight !== "gone") {
            if ((root.locked || root.asleep) && root.kind === "phone" && root.seen === root.chosen)
                root.lostPhone = root.chosenId;
            root.seen = "";
        }
    }

    function endCount(): void {
        clock.stop();
        root.warned = false;
        notices.takeBack("gone");
    }

    function stay(): void {
        root.endCount();
        root.seen = "";
    }

    function warn(): void {
        root.warned = true;
        clock.start();
        notices.tell(Tr.tr("This computer locks in %1 seconds").arg(root.warnedSeconds), Tr.tr("%1 is gone. Press a key or move the mouse to keep it open.").arg(kept.values.name), "system-lock-screen", {
            about: "gone",
            options: ["-u", "critical", "-t", String(root.warnedSeconds * 1000)]
        });
    }

    onSightChanged: root.judge()
    onRadioOffChanged: root.judge()
    onChosenChanged: Qt.callLater(root.judge)
    onKindChanged: root.readUsb()
    onLockedChanged: {
        if (root.locked)
            return;
        // BlueZ itself tries for two minutes only: https://github.com/bluez/bluez/blob/5.88/src/main.conf, ReconnectIntervals
        const device = root.lostPhone !== "" && root.bluetooth.enabled ? root.bluetooth.device(root.lostPhone) : null;
        root.lostPhone = "";
        if (device && !device.connected)
            device.connect();
    }

    Connections {
        target: SessionManager

        function onAboutToSleep(): void {
            root.asleep = true;
        }

        function onResumed(): void {
            root.usb = null;
            root.asleep = false;
            root.readUsb();
        }
    }

    Timer {
        id: clock

        interval: (root.warned ? root.warnedSeconds : root.graceSeconds) * 1000
        onTriggered: {
            if (!root.warned)
                return root.warn();
            if (!touch.isIdle)
                return root.stay();
            root.endCount();
            root.session.lock();
        }
    }

    IdleMonitor {
        id: touch

        enabled: root.warned
        timeout: 1
        respectInhibitors: false
        onIsIdleChanged: {
            if (!touch.isIdle && root.warned)
                root.stay();
        }
    }

    Notices {
        id: notices

        app: Tr.tr("Lock")
    }

    HelperProcess {
        id: helper

        script: `file://${Paths.core}`
    }

    Kept {
        id: kept

        name: "walk-away"
        standards: ({ thing: "", name: "" })
    }
}
