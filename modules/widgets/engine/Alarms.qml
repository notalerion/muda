// SPDX-License-Identifier: GPL-3.0-or-later
// Alarms, timers and reminders of the calendar. The only part of the widgets that works with the board closed:
// one timer to the next moment, at most a quarter of an hour, because the clock of a timer stands still while the PC sleeps.
// From sleep the PC is woken by a timer of systemd (wake).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.profiles.services
import qs.services

Scope {
    id: root

    required property var engine
    readonly property var alarms: root.engine.data.alarms?.list ?? []
    readonly property var timers: root.engine.data.timer?.list ?? []
    readonly property var calendar: root.engine.services?.calendar ?? null
    readonly property var coming: root.calendar?.coming ?? []
    readonly property real renewAt: root.calendar?.renewAt ?? 0
    property var events: []
    property real checked: Date.now()

    readonly property int awakeBeforeRinging: 45000
    property real wakeAt: 0
    readonly property bool lidClosed: root.engine.services?.displays?.lidClosed ?? false
    readonly property real wakeSecond: root.lidClosed ? 0 : Math.ceil(root.wakeAt / 1000)
    property bool asked: false
    property bool able: true
    readonly property bool wakes: root.able && !root.lidClosed

    property bool heard: true
    property bool aloud: true
    property bool volumeOwed: false
    readonly property string outputs: root.volumeOwed ? `${root.engine.services?.audio?.sinks.map(d => d.id).join(" ")} ${Audio.volume} ${Audio.muted}` : ""

    onOutputsChanged: {
        if (root.volumeOwed)
            root.giveBack();
    }
    Component.onCompleted: root.giveBack()

    function giveBack(): void {
        ringer.call(["back"], said => root.volumeOwed = said.owed ?? root.volumeOwed, null);
    }

    function askWhetherHeard(): void {
        ringer.call(["can"], said => {
            root.heard = said.heard ?? true;
            root.aloud = said.aloud ?? true;
        }, null);
    }

    HelperProcess {
        id: ringer

        script: "ring.py"
        limit: 30
    }

    onWakeSecondChanged: root.setWake()

    function setWake(): void {
        root.asked = true;
        waker.call([String(root.wakeSecond)], said => root.able = said.text.trim() === "yes");
    }

    function askOnce(): void {
        if (!root.asked)
            root.setWake();
    }

    HelperProcess {
        id: waker

        script: `${root.engine.folder}/engine/wake`
        text: true
        latest: true
        repeats: true
        limit: 10
    }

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

    function sayWhen(event: var): string {
        const start = new Date(event.start);
        const day = start.toDateString() === new Date().toDateString() ? "" : root.engine.longDate(start);
        return [day, event.time ? root.engine.services?.clock?.time(start) ?? event.time : ""].filter(Boolean).join(", ") || root.engine.tr("Today");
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
            root.ring(a.label || root.engine.tr("Alarm"), root.engine.services?.clock?.time(new Date(at)) ?? "", late(at), a.silent ? "" : "alarm", () => root.setAlarm(a.id, { snooze: Date.now() + 540000 }));
        }
        for (const t of root.timers) {
            if (!t.end || t.end > now)
                continue;
            root.saveTimers(root.timers.map(o => o.id === t.id ? Object.assign({}, o, { end: 0, left: o.length }) : o));
            root.ring(t.label || root.engine.tr("Timer"), root.engine.tr("Time is up"), late(t.end), "timer", null);
        }
        if (root.engine.loaded)
            root.remind(since, now);
        if (root.renewAt > 0 && now >= root.renewAt)
            root.calendar.renew();
        root.plan();
    }

    function remind(since: real, now: real): void {
        const store = root.engine.data.calendar ?? {};
        const told = store.told ?? {};
        const due = root.events.filter(e => e.at <= now && (e.at > since || e.over > now) && !(e.id in told));
        if (due.length === 0)
            return;
        const kept = Object.keys(told).filter(id => told[id] > now).map(id => [id, told[id]]);
        root.engine.save("calendar", Object.assign({}, store, { told: [...kept, ...due.map(e => [e.id, e.over])].reduce((all, [id, over]) => Object.assign(all, { [id]: over }), {}) }));
        for (const e of due)
            notices.tell(e.title, root.sayWhen(e), "office-calendar", { app: root.engine.tr("Calendar") });
    }

    function plan(): void {
        const now = Date.now();
        const ringing = [...root.alarms.map(a => root.next(a, now)), ...root.timers.map(t => t.end || 0)].filter(t => t > now);
        const first = ringing.length > 0 ? Math.min(...ringing) : 0;
        root.wakeAt = first - root.awakeBeforeRinging > now ? first - root.awakeBeforeRinging : first;
        const all = [...ringing, root.wakeAt, ...root.events.map(e => e.at), root.renewAt].filter(t => t > now);
        wake.stop();
        if (all.length === 0)
            return;
        wake.interval = Math.max(50, Math.min(900000, Math.min(...all) - now + 20));
        wake.start();
    }

    onAlarmsChanged: Qt.callLater(root.plan)
    onTimersChanged: Qt.callLater(root.plan)
    onRenewAtChanged: Qt.callLater(root.plan)
    onComingChanged: {
        if (root.engine.loaded)
            root.look();
        root.events = root.coming;
        if (root.engine.loaded)
            root.look();
    }

    Timer {
        id: wake

        onTriggered: root.look()
    }

    function ring(title: string, text: string, late: bool, kind: string, snooze: var): void {
        const sounding = late || kind === "" ? null : bell.createObject(root, { kind });
        notices.tell(title, text, `${root.engine.folder}/alarms/icon.svg`, {
            options: ["-u", late ? "normal" : "critical"],
            buttons: [...(snooze ? [["snooze", root.engine.tr("Snooze")]] : []), ["stop", root.engine.tr("Dismiss")]],
            pressed: key => {
                if (key === "snooze")
                    snooze();
            },
            over: () => sounding?.stop()
        });
    }

    Notices {
        id: notices

        app: root.engine.tr("Clock")
    }

    Component {
        id: bell

        Process {
            id: one

            required property string kind

            running: true
            command: ["setpriv", "--pdeathsig", "TERM", "python3", Quickshell.shellPath("profiles/services/ring.py"), one.kind]
            onRunningChanged: {
                if (!running)
                    root.giveBack();
            }

            function stop(): void {
                if (one.running)
                    one.runningChanged.connect(() => one.destroy());
                else
                    one.destroy();
                one.running = false;
            }
        }
    }
}
