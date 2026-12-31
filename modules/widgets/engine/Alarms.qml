// SPDX-License-Identifier: GPL-3.0-or-later
// Alarms, timers and reminders of the calendar. The only part of the widgets that works with the board closed:
// one timer to the next moment, at most a quarter of an hour, because the clock of a timer stands still while the PC sleeps.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.profiles.services

Scope {
    id: root

    required property var engine
    readonly property var alarms: root.engine.data.alarms?.list ?? []
    readonly property var timers: root.engine.data.timer?.list ?? []
    readonly property var events: root.engine.data.calendar?.events ?? []
    property real checked: Date.now()

    // The next time an alarm rings after `from`; 0 for never. Days: 0 is Sunday; none means once
    function next(alarm: var, from: real): real {
        if (alarm.snooze > from)
            return alarm.snooze;
        if (!alarm.on)
            return 0;
        const [h, m] = alarm.time.split(":").map(Number);
        const day = new Date(from);
        for (let i = 0; i < 8; i++) {
            const at = new Date(day.getFullYear(), day.getMonth(), day.getDate() + i, h, m);
            if (at.getTime() > from && (!alarm.days?.length || alarm.days.includes(at.getDay())))
                return at.getTime();
        }
        return 0;
    }

    function startOf(event: var): real {
        if (!event.time)
            return 0;
        const [y, mo, d] = event.date.split("-").map(Number);
        const [h, m] = event.time.split(":").map(Number);
        return new Date(y, mo - 1, d, h, m).getTime();
    }

    function saveAlarms(list: var): void {
        root.engine.save("alarms", { list });
    }

    function saveTimers(list: var): void {
        root.engine.save("timer", { list });
    }

    function setAlarm(id: string, what: var): void {
        root.saveAlarms(root.alarms.map(a => a.id === id ? Object.assign({}, a, what) : a));
    }

    function look(): void {
        const now = Date.now();
        const since = Math.min(root.checked, now); // the clock may have been set back
        root.checked = now;
        // Something of long ago, when the PC slept, is told without a sound
        const late = at => now - at > 600000;
        for (const a of root.alarms) {
            const at = root.next(a, since);
            if (at === 0 || at > now)
                continue;
            if (!a.days?.length || a.snooze)
                root.setAlarm(a.id, { on: Boolean(a.days?.length), snooze: 0 });
            root.ring(a.label || root.engine.tr("Alarm"), new Date(at).toLocaleTimeString(Qt.locale(root.engine.services?.i18n?.locale || "en_US"), Locale.ShortFormat), late(at), () => root.setAlarm(a.id, { snooze: Date.now() + 540000 }));
        }
        for (const t of root.timers) {
            if (!t.end || t.end > now)
                continue;
            root.saveTimers(root.timers.map(o => o.id === t.id ? Object.assign({}, o, { end: 0, left: o.length }) : o));
            root.ring(t.label || root.engine.tr("Timer"), root.engine.tr("Time is up"), late(t.end), null);
        }
        for (const e of root.events) {
            const at = root.startOf(e);
            if (at > since && at <= now)
                notices.tell(e.title, e.time, "office-calendar", { app: root.engine.tr("Calendar") });
        }
        root.plan();
    }

    function plan(): void {
        const now = Date.now();
        const all = [...root.alarms.map(a => root.next(a, now)), ...root.timers.map(t => t.end || 0), ...root.events.map(root.startOf)].filter(t => t > now);
        wake.stop();
        if (all.length === 0)
            return;
        wake.interval = Math.max(50, Math.min(900000, Math.min(...all) - now + 20));
        wake.start();
    }

    onAlarmsChanged: Qt.callLater(root.plan)
    onTimersChanged: Qt.callLater(root.plan)
    onEventsChanged: Qt.callLater(root.plan)

    Timer {
        id: wake

        onTriggered: root.look()
    }

    function ring(title: string, text: string, quiet: bool, snooze: var): void {
        const sounding = quiet ? null : bell.createObject(root);
        notices.tell(title, text, `${root.engine.folder}/alarms/icon.svg`, {
            options: ["-u", quiet ? "normal" : "critical"],
            buttons: [...(snooze ? [["snooze", root.engine.tr("Snooze")]] : []), ["stop", root.engine.tr("Dismiss")]],
            pressed: key => {
                if (key === "snooze")
                    snooze();
            },
            over: () => sounding?.destroy()
        });
    }

    Notices {
        id: notices

        app: root.engine.tr("Clock")
    }

    Component {
        id: bell

        Scope {
            id: one

            property int rounds: 0

            Process {
                id: sound

                running: true
                command: ["pw-play", "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga"]
                onExited: code => { // qmllint disable signal-handler-parameters
                    one.rounds += 1;
                    if (code === 0 && one.rounds < 30)
                        again.start();
                }
            }

            Timer {
                id: again

                interval: 700
                onTriggered: sound.running = true
            }
        }
    }
}
