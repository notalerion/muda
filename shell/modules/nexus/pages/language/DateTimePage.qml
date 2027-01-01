// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.modules.nexus
import qs.modules.nexus.common

// The clock of the system: by itself or by hand, the zone, the time in other places
PageBase {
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
    isSubPage: true
    Component.onCompleted: {
        root.day = Qt.formatDate(new Date(), "yyyy-MM-dd");
        root.hour = Qt.formatTime(new Date(), "HH:mm");
        root.lang?.load();
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Headline {
            text: root.timeText(Time.date)
            subtext: [Time.date.toLocaleDateString(Tr.locale, Locale.LongFormat), root.clock.zone ? root.lang.zoneName(root.clock.zone) : ""].filter(Boolean).join(" · ")
        }

        NoteText {
            bad: true
            text: root.clock.ok === false ? Tr.tr("The clock can be changed here only with the time service of systemd, which does not answer.") : root.lang?.error ?? ""
        }

        Group {
            title: Tr.tr("Time zone")

            ToggleRow {
                disabled: root.clock.ok === false
                icon.name: "globe"
                text: Tr.tr("Set the time zone by itself")
                subtext: Tr.tr("Asks ipwho.is where the network is, when you come to a new one")
                checked: Boolean(root.lang?.autoZone)
                onToggled: root.lang.setAutoZone(checked)
            }

            PickRow {
                page: root
                enabled: root.can && !root.lang?.autoZone
                icon: "globe"
                label: Tr.tr("Time zone")
                choices: root.zones
                value: root.clock.zone ?? ""
                fallbackText: root.clock.zone ?? ""
                onPicked: value => root.lang.setZone(value)
            }
        }

        Group {
            title: Tr.tr("Clock")

            ChoiceRow {
                icon: "schedule"
                label: Tr.tr("Clock format")
                subtext: SettingsKit.services?.clock.formsText ?? ""
                choices: SettingsKit.services?.clock.forms ?? []
                value: SettingsKit.services?.clock.form
                onPicked: value => SettingsKit.services.clock.setForm(value)
            }

            ToggleRow {
                disabled: !root.clock.canAuto || !root.can
                icon.name: "schedule"
                text: Tr.tr("Set the time by itself")
                subtext: root.clock.ok !== false && root.clock.zone && !root.clock.canAuto ? Tr.tr("No program that asks a time server is installed") : root.clock.server ? Tr.tr("Time server: %1").arg(root.clock.server) : ""
                checked: Boolean(root.clock.auto)
                onToggled: root.lang.setAuto(checked)
            }

            ToggleRow {
                visible: Boolean(root.lang?.besideWindows)
                disabled: !root.can
                icon.name: "monitor"
                text: Tr.tr("Windows is on this computer too: keep its clock right")
                subtext: Tr.tr("The clock of the computer stays in local time, as Windows reads it")
                checked: Boolean(root.clock.localBoard)
                onToggled: root.lang.setLocalBoard(checked)
            }

            RowButton {
                icon: "sync"
                text: root.lang?.busy === "sync" ? Tr.tr("Asking the time server...") : Tr.tr("Set it right now")
                subtext: root.clock.last > 0 ? Tr.tr("Last time: %1").arg(new Date(root.clock.last).toLocaleString(Tr.locale, Locale.ShortFormat)) : root.clock.synced ? Tr.tr("The clock is right") : Tr.tr("Not done yet")
                disabled: !root.clock.canSync || !root.can
                onClicked: root.lang.sync()
            }

            TextFieldRow {
                visible: !root.clock.auto
                enabled: root.can
                label: Tr.tr("Date")
                subtext: Tr.tr("Year-month-day")
                maximumLength: 10
                value: root.day
                onValueEdited: value => root.day = value
            }

            TextFieldRow {
                visible: !root.clock.auto
                enabled: root.can
                label: Tr.tr("Time")
                subtext: Tr.tr("Hours:minutes, from 00:00 to 23:59")
                maximumLength: 5
                smallField: true
                value: root.hour
                onValueEdited: value => root.hour = value
            }

            RowButton {
                visible: !root.clock.auto
                icon: "check"
                text: Tr.tr("Set this date and time")
                subtext: root.valid ? root.byHand.toLocaleString(Tr.locale, Locale.LongFormat) : Tr.tr("This is not a date and time")
                disabled: !root.valid || !root.can
                onClicked: root.lang.setTime(root.byHand)
            }
        }

        Group {
            visible: root.barClock.length > 0
            title: Tr.tr("In the bar")

            ToggleRow {
                visible: root.barClock.includes("seconds")
                icon.name: "schedule"
                text: Tr.tr("Seconds")
                checked: Boolean(root.options?.get("seconds"))
                onToggled: root.options.set("seconds", checked)
            }

            ToggleRow {
                visible: root.barClock.includes("weekday")
                icon.name: "calendar_month"
                text: Tr.tr("Day of the week")
                checked: Boolean(root.options?.get("weekday"))
                onToggled: root.options.set("weekday", checked)
            }

            ChoiceRow {
                visible: root.barClock.includes("dateForm")
                icon: "calendar_month"
                label: Tr.tr("Calendar format")
                choices: [{ text: Tr.tr("Short"), value: "short" }, { text: Tr.tr("With the month's name"), value: "long" }, { text: Tr.tr("Year-month-day"), value: "iso" }, { text: Tr.tr("None"), value: "none" }]
                value: root.options?.get("dateForm")
                onPicked: value => root.options.set("dateForm", value)
            }
        }

        Group {
            visible: Boolean(root.calendar?.there)
            title: Tr.tr("Calendar")

            TextFieldRow {
                icon: "calendar_month"
                label: Tr.tr("Another calendar")
                subtext: Tr.tr("Address or .ics file. It is only read, and shows in every calendar of the desktop")
                value: root.calendar?.another ?? ""
                onEditingFinished: value => root.calendar.setAnother(value)
            }

            NoteText {
                bad: true
                text: root.calendar?.anotherError ?? ""
            }
        }

        Group {
            title: Tr.tr("Time in other places")

            Repeater {
                model: root.lang?.clocks ?? []

                InfoRow {
                    id: other

                    required property string modelData
                    readonly property date there: root.lang.dateIn(other.modelData, Time.date)
                    readonly property bool inBar: root.barClock.includes("secondZone") && root.options?.get("secondZone") === other.modelData

                    icon: "schedule"
                    label: `${root.timeText(other.there)}  ${root.lang.clockNames[other.modelData] || root.lang.zoneName(other.modelData)}`
                    subtext: other.there.toLocaleDateString(Tr.locale, Locale.LongFormat)
                    actions: [
                        ...(root.barClock.includes("secondZone") ? [{ text: other.inBar ? Tr.tr("Hide in the bar") : Tr.tr("Show in the bar"), run: () => root.options.set("secondZone", other.inBar ? "" : other.modelData) }] : []),
                        { text: Tr.tr("Remove"), run: () => root.dropClock(other.modelData, other.inBar) }
                    ]
                }
            }

            Repeater {
                model: root.lang?.clocks ?? []

                TextFieldRow {
                    id: own

                    required property string modelData

                    label: Tr.tr("Name for %1").arg(root.lang.zoneName(own.modelData))
                    subtext: Tr.tr("Shown in place of the city, for example who lives there")
                    maximumLength: 40
                    value: root.lang.clockNames[own.modelData] ?? ""
                    onEditingFinished: value => root.lang.nameClock(own.modelData, value)
                }
            }

            PickRow {
                visible: (root.lang?.clocks.length ?? 0) < SettingsKit.numberValue("clockPlaces", 2)
                page: root
                icon: "add"
                label: Tr.tr("Add a place")
                choices: root.zones.filter(z => !root.lang.clocks.includes(z.value))
                onPicked: value => root.lang.addClock(value)
            }
        }
    }
}
