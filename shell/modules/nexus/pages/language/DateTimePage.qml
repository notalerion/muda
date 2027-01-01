// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.services
import qs.modules.nexus
import qs.modules.nexus.common

// The clock of the system: by itself or by hand, the zone, the time in other places
RowsPage {
    id: root

    readonly property var lang: SettingsKit.services?.timelang ?? null
    readonly property var clock: root.lang?.clock ?? ({})
    readonly property bool can: root.clock.ok !== false && !root.lang?.busy
    readonly property var options: SettingsKit.services?.taskbar ?? null
    readonly property var calendar: SettingsKit.services?.calendar ?? null
    readonly property var barClock: SettingsKit.kit?.barClock ?? []
    readonly property var zones: (root.lang?.zones ?? []).map(z => ({ text: z.text, value: z.id }))
    property string day
    property string hour
    readonly property date byHand: {
        const [y, m, d] = root.day.split("-").map(Number);
        const [h, min] = root.hour.split(":").map(Number);
        return new Date(y, m - 1, d, h, min);
    }
    // "2026-02-31" would be another day
    readonly property bool valid: /^20\d\d-\d\d-\d\d$/.test(root.day) && /^([01]\d|2[0-3]):[0-5]\d$/.test(root.hour) && Qt.formatDate(root.byHand, "yyyy-MM-dd") === root.day

    function dropClock(zone: string, inBar: bool): void {
        if (inBar)
            root.options.set("secondZone", "");
        root.lang.removeClock(zone);
    }

    function timeText(date: date): string {
        return SettingsKit.services?.clock.time(date) ?? "";
    }

    title: Tr.tr("Date & time")
    Component.onCompleted: {
        root.day = Qt.formatDate(new Date(), "yyyy-MM-dd");
        root.hour = Qt.formatTime(new Date(), "HH:mm");
        root.lang?.load();
    }

    Headline {
        text: root.timeText(Time.date)
        subtext: [Time.date.toLocaleDateString(Tr.locale, Locale.LongFormat), root.clock.zone ? root.lang.zoneName(root.clock.zone) : ""].filter(Boolean).join(" · ")
    }

    NoteText {
        bad: true
        text: root.clock.ok === false ? Tr.tr("The clock can be changed here only with the time service of systemd, which does not answer.") : root.lang?.error ?? ""
    }

    SettingRows {
        title: Tr.tr("Time zone")
        page: root
        table: [
            {
                icon: "globe", text: Tr.tr("Set the time zone by itself"), about: Tr.tr("Asks ipwho.is where the network is, when you come to a new one"),
                off: () => root.clock.ok === false,
                get: () => root.lang?.autoZone, set: on => root.lang.setAutoZone(on)
            },
            {
                icon: "globe", text: Tr.tr("Time zone"),
                off: () => !(root.can && !root.lang?.autoZone), long: true, choices: () => root.zones, otherwise: () => root.clock.zone,
                get: () => root.clock.zone ?? "", set: value => root.lang.setZone(value)
            }
        ]
    }

    SettingRows {
        title: Tr.tr("Clock")
        table: [
            {
                icon: "schedule", text: Tr.tr("Clock format"), about: () => SettingsKit.services?.clock.formsText ?? "",
                choices: () => SettingsKit.services?.clock.forms ?? [], get: () => SettingsKit.services?.clock.form,
                set: value => SettingsKit.services.clock.setForm(value)
            },
            {
                icon: "schedule", text: Tr.tr("Set the time by itself"),
                about: () => root.clock.ok !== false && root.clock.zone && !root.clock.canAuto ? Tr.tr("No program that asks a time server is installed") : root.clock.server ? Tr.tr("Time server: %1").arg(root.clock.server) : "",
                off: () => !root.clock.canAuto || !root.can, get: () => root.clock.auto, set: on => root.lang.setAuto(on)
            },
            {
                icon: "monitor", text: Tr.tr("Windows is on this computer too: keep its clock right"),
                about: Tr.tr("The clock of the computer stays in local time, as Windows reads it"),
                shown: () => Boolean(root.lang?.besideWindows), off: () => !root.can, get: () => root.clock.localBoard, set: on => root.lang.setLocalBoard(on)
            },
            {
                icon: "sync", text: () => root.lang?.busy === "sync" ? Tr.tr("Asking the time server...") : Tr.tr("Set it right now"),
                about: () => root.clock.last > 0 ? Tr.tr("Last time: %1").arg(new Date(root.clock.last).toLocaleString(Tr.locale, Locale.ShortFormat)) : root.clock.synced ? Tr.tr("The clock is right") : Tr.tr("Not done yet"),
                off: () => !root.clock.canSync || !root.can, run: () => root.lang.sync()
            },
            {
                text: Tr.tr("Date"), about: Tr.tr("Year-month-day"),
                shown: () => !root.clock.auto, off: () => !root.can, hint: "", most: 10,
                get: () => root.day, typing: value => root.day = value
            },
            {
                text: Tr.tr("Time"), about: Tr.tr("Hours:minutes, from 00:00 to 23:59"),
                shown: () => !root.clock.auto, off: () => !root.can, hint: "", most: 5, small: true,
                get: () => root.hour, typing: value => root.hour = value
            },
            {
                icon: "check", text: Tr.tr("Set this date and time"),
                about: () => root.valid ? root.byHand.toLocaleString(Tr.locale, Locale.LongFormat) : Tr.tr("This is not a date and time"),
                shown: () => !root.clock.auto, off: () => !root.valid || !root.can,
                run: () => root.lang.setTime(root.byHand)
            }
        ]
    }

    SettingRows {
        visible: root.barClock.length > 0
        title: Tr.tr("In the bar")
        table: [
            {
                icon: "schedule", text: Tr.tr("Seconds"),
                shown: () => root.barClock.includes("seconds"), get: () => root.options?.get("seconds"), set: on => root.options.set("seconds", on)
            },
            {
                icon: "calendar_month", text: Tr.tr("Day of the week"),
                shown: () => root.barClock.includes("weekday"), get: () => root.options?.get("weekday"), set: on => root.options.set("weekday", on)
            },
            {
                icon: "calendar_month", text: Tr.tr("Calendar format"),
                shown: () => root.barClock.includes("dateForm"),
                choices: [{ text: Tr.tr("Short"), value: "short" }, { text: Tr.tr("With the month's name"), value: "long" }, { text: Tr.tr("Year-month-day"), value: "iso" }, { text: Tr.tr("None"), value: "none" }],
                get: () => root.options?.get("dateForm"), set: value => root.options.set("dateForm", value)
            }
        ]
    }

    SettingRows {
        visible: Boolean(root.calendar?.there)
        title: Tr.tr("Calendar")
        table: [
            {
                icon: "calendar_month", text: Tr.tr("Another calendar"), about: Tr.tr("Address or .ics file. It is only read, and shows in every calendar of the desktop"),
                hint: "",
                get: () => root.calendar?.another ?? "", set: value => root.calendar.setAnother(value)
            },
            { note: () => root.calendar?.anotherError, bad: true }
        ]
    }

    SettingRows {
        title: Tr.tr("Time in other places")
        page: root
        table: [
            {
                each: () => root.lang?.clocks,
                row: other => {
                    const there = root.lang.dateIn(other, Time.date);
                    const inBar = root.barClock.includes("secondZone") && root.options?.get("secondZone") === other;
                    return {
                        id: other, icon: "schedule", text: `${root.timeText(there)}  ${root.lang.clockNames[other] || root.lang.zoneName(other)}`,
                        about: there.toLocaleDateString(Tr.locale, Locale.LongFormat),
                        actions: [
                            ...(root.barClock.includes("secondZone") ? [{ text: inBar ? Tr.tr("Hide in the bar") : Tr.tr("Show in the bar"), run: () => root.options.set("secondZone", inBar ? "" : other) }] : []),
                            { text: Tr.tr("Remove"), run: () => root.dropClock(other, inBar) }
                        ]
                    };
                }
            },
            {
                each: () => root.lang?.clocks,
                row: own => ({
                    id: own, text: Tr.tr("Name for %1").arg(root.lang.zoneName(own)), about: Tr.tr("Shown in place of the city, for example who lives there"),
                    hint: "", most: 40,
                    get: () => root.lang.clockNames[own] ?? "", set: value => root.lang.nameClock(own, value)
                })
            },
            {
                icon: "add", text: Tr.tr("Add a place"),
                shown: () => (root.lang?.clocks.length ?? 0) < SettingsKit.numberValue("clockPlaces", 2), long: true,
                choices: () => root.zones.filter(z => !root.lang.clocks.includes(z.value)), otherwise: Tr.tr("Add"),
                get: () => null, set: value => root.lang.addClock(value)
            }
        ]
    }
}
