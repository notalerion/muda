// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Date & time: by itself, by hand, the zone, how the taskbar writes it, more clocks
Page {
    id: root

    readonly property var lang: root.services?.timelang ?? null
    readonly property var clock: root.lang?.clock ?? ({})
    readonly property var options: root.services?.taskbar ?? null
    readonly property var words: Qt.locale(root.services?.i18n?.locale ?? "")
    readonly property date now: root.services?.clock?.date ?? new Date()

    function count(from: int, to: int, name: var): var {
        return Array.from({ length: to - from + 1 }, (_, i) => ({ text: name ? name(from + i) : String(from + i), value: from + i }));
    }

    Component.onCompleted: root.lang?.load()

    ClockHeader { page: root }
    Label {
        page: root
        width: root.width
        visible: root.clock.ok === false
        wrapMode: Text.Wrap
        bottomPadding: 12
        text: root.tr("The clock can be changed here only with the time service of systemd, which does not answer.")
    }
    SwitchRow {
        page: root
        enabled: root.clock.ok !== false
        icon: "router"
        title: root.tr("Set time zone automatically")
        sub: root.tr("Asks ip-api.com where the network is, when you come to a new one")
        on: Boolean(root.lang?.autoZone)
        onMoved: v => root.lang.setAutoZone(v)
    }
    PickRow {
        page: root
        enabled: root.clock.ok !== false && !root.lang?.autoZone
        icon: "globe"
        title: root.tr("Time zone")
        choices: (root.lang?.zones ?? []).map(z => ({ text: z.text, value: z.id }))
        value: root.clock.zone ?? ""
        otherText: root.clock.zone ?? ""
        onPicked: v => root.lang.setZone(v)
    }
    SwitchRow {
        page: root
        enabled: Boolean(root.clock.canAuto)
        icon: "schedule"
        title: root.tr("Set time automatically")
        sub: root.clock.ok !== false && root.clock.zone && !root.clock.canAuto ? root.tr("No program that asks a time server is installed") : ""
        on: Boolean(root.clock.auto)
        onMoved: v => root.lang.setAuto(v)
    }
    ButtonRow {
        page: root
        icon: "edit"
        title: root.tr("Set the date and time manually")
        button: root.tr("Change")
        ready: root.clock.ok !== false && !root.clock.auto
        onPressed: byHand.open()
    }
    ErrorLabel {
        page: root
        width: root.width
        text: root.lang?.error ?? ""
    }

    Heading {
        page: root
        text: root.tr("Additional settings")
    }
    ButtonRow {
        page: root
        icon: "update"
        title: root.tr("Sync now")
        sub: [root.clock.last > 0 ? root.tr("Last successful time synchronization: %1").arg(new Date(root.clock.last).toLocaleString(root.words, Locale.ShortFormat)) : root.clock.synced ? root.tr("The clock is synchronized") : root.tr("Not synchronized yet"), root.clock.server ? root.tr("Time server: %1").arg(root.clock.server) : ""].filter(Boolean).join("\n")
        button: root.lang?.busy === "sync" ? root.tr("Syncing...") : root.tr("Sync now")
        ready: Boolean(root.clock.canSync) && root.lang?.busy !== "sync"
        onPressed: root.lang.sync()
    }
    Expander {
        page: root
        visible: root.options !== null
        icon: "dock_to_bottom"
        title: root.tr("Show time and date in the system tray")
        sub: root.tr("Seconds, calendar format")

        InnerRow {
            page: root
            title: root.tr("Show seconds in system tray clock (uses more power)")

            RowSwitch {
                anchors.rightMargin: 16
                page: root
                on: Boolean(root.options?.get("seconds"))
                onMoved: v => root.options.set("seconds", v)
            }
        }
        InnerRow {
            page: root
            title: root.tr("12-hour clock")

            RowSwitch {
                anchors.rightMargin: 16
                page: root
                on: Boolean(root.options?.get("hours12"))
                onMoved: v => root.options.set("hours12", v)
            }
        }
        InnerRow {
            page: root
            title: root.tr("Day of the week")

            RowSwitch {
                anchors.rightMargin: 16
                page: root
                on: Boolean(root.options?.get("weekday"))
                onMoved: v => root.options.set("weekday", v)
            }
        }
        InnerCombo {
            page: root
            title: root.tr("Calendar format")
            value: root.options?.get("dateForm")
            choices: [
                { text: root.tr("Short"), value: "short" },
                { text: root.tr("With the month's name"), value: "long" },
                { text: root.tr("Year-month-day"), value: "iso" },
                { text: root.tr("None"), value: "none" }
            ]
            onPicked: v => root.options.set("dateForm", v)
        }
    }

    Heading {
        page: root
        text: root.tr("Additional clocks")
    }
    Repeater {
        model: root.lang?.clocks ?? []

        LinkRow {
            id: more

            required property string modelData
            readonly property date there: root.lang.dateIn(more.modelData, root.now)
            readonly property bool inBar: root.options?.get("secondZone") === more.modelData

            page: root
            arrow: false
            icon: "schedule"
            title: `${root.lang.zoneName(more.modelData)}: ${root.options?.timeText(more.there, false) ?? Qt.formatTime(more.there, "HH:mm")}`
            sub: more.there.toLocaleDateString(root.words, "dddd, d MMMM")

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                PushButton {
                    page: root
                    visible: root.options !== null
                    text: more.inBar ? root.tr("Hide in taskbar") : root.tr("Show in taskbar")
                    onClicked: root.options.set("secondZone", more.inBar ? "" : more.modelData)
                }
                PushButton {
                    page: root
                    text: root.tr("Remove")
                    onClicked: {
                        if (more.inBar)
                            root.options.set("secondZone", "");
                        root.lang.removeClock(more.modelData);
                    }
                }
            }
        }
    }
    PickRow {
        page: root
        icon: "add"
        title: root.tr("Add a clock")
        sub: root.tr("The time in another place")
        verb: true
        otherText: root.tr("Choose a place")
        choices: (root.lang?.zones ?? []).filter(z => !root.lang.clocks.includes(z.id)).map(z => ({ text: z.text, value: z.id }))
        onPicked: v => root.lang.addClock(v)
    }

    Heading {
        page: root
        text: root.tr("Related links")
    }
    LinkRow {
        page: root
        icon: "globe"
        title: root.tr("Language & region")
        sub: root.tr("Regional format, first day of the week")
        onOpened: root.go(1056, -1)
    }

    Dialog {
        id: byHand

        property int year: 2026
        property int month: 1
        property int day: 1
        property int hour: 0
        property int minute: 0
        readonly property int days: new Date(byHand.year, byHand.month, 0).getDate()

        page: root
        title: root.tr("Change date and time")
        accept: root.tr("Change")
        onOpened: {
            const d = new Date();
            byHand.year = d.getFullYear();
            byHand.month = d.getMonth() + 1;
            byHand.day = d.getDate();
            byHand.hour = d.getHours();
            byHand.minute = d.getMinutes();
        }
        onAccepted: root.lang.setTime(new Date(byHand.year, byHand.month - 1, Math.min(byHand.day, byHand.days), byHand.hour, byHand.minute))

        Label {
            page: root
            text: root.tr("Date")
        }
        Row {
            spacing: 8

            PickBox {
                page: root
                width: 150
                choices: root.count(1, 12, m => root.words.standaloneMonthName(m - 1))
                value: byHand.month
                onPicked: v => byHand.month = v
            }
            PickBox {
                page: root
                width: 80
                choices: root.count(1, byHand.days, null)
                value: Math.min(byHand.day, byHand.days)
                onPicked: v => byHand.day = v
            }
            PickBox {
                page: root
                width: 100
                choices: root.count(2020, 2060, null)
                value: byHand.year
                otherText: String(byHand.year)
                onPicked: v => byHand.year = v
            }
        }
        Label {
            page: root
            topPadding: 12
            text: root.tr("Time")
        }
        Row {
            spacing: 8

            PickBox {
                page: root
                width: 100
                choices: root.count(0, 23, n => String(n).padStart(2, "0"))
                value: byHand.hour
                onPicked: v => byHand.hour = v
            }
            PickBox {
                page: root
                width: 100
                choices: root.count(0, 59, n => String(n).padStart(2, "0"))
                value: byHand.minute
                onPicked: v => byHand.minute = v
            }
        }
    }
}
