// SPDX-License-Identifier: GPL-3.0-or-later
// From: nightLight.qml beside it. The times at which do not disturb comes by itself
import QtQuick
import Quickshell
import Caelestia.I18n
import Caelestia.Services
import qs.services
import qs.utils
import "quietTimes.js" as Times

Scope {
    id: root

    required property var clock

    readonly property string reason: "time"
    property var now: ({ on: false, next: 0 })
    readonly property bool on: root.now.on
    readonly property string untilText: root.on ? root.clock.time(new Date(root.now.next)) : ""

    readonly property bool planned: kept.values.on
    readonly property int from: kept.values.from
    readonly property int to: kept.values.to
    readonly property var days: kept.values.days

    readonly property var hourChoices: Array.from({ length: 24 }, (_, h) => ({ text: root.hourText(h * 60), value: h * 60 }))
    readonly property var fromChoices: root.hourChoices.filter(c => c.value !== root.to)
    readonly property var toChoices: root.hourChoices.filter(c => c.value !== root.from)
    readonly property var dayChoices: {
        const form = Qt.locale();
        return Array.from({ length: 7 }, (_, i) => (form.firstDayOfWeek + i) % 7).map(day => ({ text: form.standaloneDayName(day), value: day }));
    }
    readonly property string daysText: {
        const chosen = root.dayChoices.filter(c => root.days.includes(c.value));
        return chosen.length === 7 ? Tr.tr("Every day") : chosen.map(c => Qt.locale().standaloneDayName(c.value, Locale.ShortFormat)).join(", ");
    }
    readonly property string text: root.planned ? Tr.tr("%1 to %2").arg(root.hourText(root.from)).arg(root.hourText(root.to)) : Tr.tr("Off")
    readonly property string note: Tr.tr("A night belongs to the day it begins. Alarms, calls and warnings still come")

    function hourText(minute: int): string {
        return root.clock.time(new Date(2000, 0, 1, 0, minute));
    }

    function plan(part: var): void {
        Notifs.liftedReasons = Notifs.liftedReasons.filter(r => r !== root.reason);
        kept.change(Object.assign({ liftedUntil: 0 }, part));
        root.look();
    }

    function setOn(on: bool): void {
        root.plan({ on: on });
    }

    function setHours(from: int, to: int): void {
        root.plan({ from: from, to: to });
    }

    function setDays(days: var): void {
        if (days.length > 0)
            root.plan({ days: days });
    }

    function setDay(day: int, on: bool): void {
        root.setDays([...root.days.filter(d => d !== day), ...(on ? [day] : [])]);
    }

    function look(): void {
        const at = Date.now();
        const now = Times.stand(kept.values, at);
        if (now.on && kept.values.liftedUntil === now.next && !Notifs.liftedReasons.includes(root.reason))
            Notifs.liftedReasons = [...Notifs.liftedReasons, root.reason];
        root.now = now;
        if (now.next > 0) {
            next.interval = Math.max(1, now.next - at);
            next.restart();
        } else {
            next.stop();
        }
    }

    Timer {
        id: next

        onTriggered: root.look()
    }

    Connections {
        target: Notifs

        function onLiftedReasonsChanged(): void {
            if (!root.on)
                return;
            const until = Notifs.liftedReasons.includes(root.reason) ? root.now.next : 0;
            if (until !== kept.values.liftedUntil)
                kept.change({ liftedUntil: until });
        }
    }

    Connections {
        target: SessionManager

        function onResumed(): void {
            root.look();
        }

        function onClockChanged(): void {
            Date.timeZoneUpdated();
            root.look();
        }
    }

    Kept {
        id: kept

        name: "quiet-times"
        standards: ({ on: false, from: 23 * 60, to: 7 * 60, days: [0, 1, 2, 3, 4, 5, 6], liftedUntil: 0 })
        onRead: root.look()
    }
}
