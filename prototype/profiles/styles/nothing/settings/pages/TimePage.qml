// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// The clock: by itself or by hand, the zone, how the bar writes it, clocks of other places
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var lang: root.services?.timelang ?? null
    readonly property var clock: root.lang?.clock ?? ({})
    readonly property bool can: root.clock.ok !== false
    readonly property var options: root.services?.taskbar ?? null
    readonly property var words: Qt.locale(root.services?.i18n?.locale ?? "")
    readonly property date now: root.services?.clock?.date ?? new Date()
    property bool byHand: false
    // What was typed as a date, null when it is none
    readonly property var typed: {
        const m = /^(20\d\d)-(\d\d?)-(\d\d?) +(\d\d?):(\d\d)$/.exec(written.text.trim());
        if (!m)
            return null;
        const [, y, mo, d, h, mi] = m.map(Number);
        const date = new Date(y, mo - 1, d, h, mi);
        return date.getMonth() === mo - 1 && date.getDate() === d && h < 24 && mi < 60 ? date : null;
    }

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function timeText(date: date): string {
        return root.options?.timeText(date, false) ?? Qt.formatTime(date, "HH:mm");
    }

    function setByHand(): void {
        if (!root.typed)
            return;
        root.lang.setTime(root.typed);
        root.byHand = false;
    }

    Component.onCompleted: root.lang?.load()

    Column {
        width: parent.width

        Text {
            x: 18
            text: root.timeText(root.now)
            color: root.kit?.fg ?? "#f2f2f2"
            font {
                family: root.kit?.dotFont ?? "Doto"
                pixelSize: 88
                weight: Font.Black
                variableAxes: ({ "ROND": 100, "wght": 900 })
            }
        }
        Words {
            kit: root.kit
            text: [root.now.toLocaleDateString(root.words, Locale.LongFormat), root.clock.zone ? root.lang.zoneName(root.clock.zone) : ""].filter(Boolean).join(" · ")
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Clock")

        Line {
            kit: root.kit
            visible: !root.can
            title: root.tr("Not possible")
            sub: root.tr("The clock can be changed here only with the time service of systemd, which does not answer.")
            bad: true
        }
        Line {
            kit: root.kit
            visible: sub !== ""
            bad: true
            title: root.tr("That did not work")
            sub: root.lang?.error ?? ""
        }
        Toggle {
            kit: root.kit
            enabled: Boolean(root.clock.canAuto)
            title: root.tr("Set time automatically")
            sub: root.can && root.clock.zone && !root.clock.canAuto ? root.tr("No program that asks a time server is installed") : ""
            on: Boolean(root.clock.auto)
            onMoved: v => root.lang.setAuto(v)
        }
        Line {
            kit: root.kit
            title: root.tr("Sync now")
            sub: [root.clock.last > 0 ? root.tr("Last successful time synchronization: %1").arg(new Date(root.clock.last).toLocaleString(root.words, Locale.ShortFormat)) : root.clock.synced ? root.tr("The clock is synchronized") : root.tr("Not synchronized yet"), root.clock.server ? root.tr("Time server: %1").arg(root.clock.server) : ""].filter(Boolean).join("\n")
            actions: [{ text: root.lang?.busy === "sync" ? root.tr("Syncing...") : root.tr("Sync now"), off: !root.clock.canSync || root.lang?.busy === "sync", run: () => root.lang.sync() }]
        }
        Line {
            kit: root.kit
            title: root.tr("Set the date and time manually")
            sub: root.clock.auto ? root.tr("Turn off the automatic time first") : ""
            actions: [{
                    text: root.byHand ? root.tr("Cancel") : root.tr("Change"),
                    off: !root.can || Boolean(root.clock.auto),
                    run: () => {
                        written.text = Qt.formatDateTime(new Date(), "yyyy-MM-dd HH:mm");
                        root.byHand = !root.byHand;
                        if (root.byHand)
                            written.input.forceActiveFocus();
                    }
                }]
        }
        Entry {
            id: written

            kit: root.kit
            visible: root.byHand
            wrong: root.typed === null
            title: root.tr("Year-month-day hour:minute")
            onAccepted: root.setByHand()
        }
        Line {
            kit: root.kit
            visible: root.byHand
            title: root.typed ? root.typed.toLocaleString(root.words, Locale.LongFormat) : root.tr("This is not a date")
            actions: [{ text: root.tr("Save"), off: root.typed === null, run: () => root.setByHand() }]
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Time zone")

        Toggle {
            kit: root.kit
            enabled: root.can
            title: root.tr("Set time zone automatically")
            sub: root.tr("Asks ip-api.com where the network is, when you come to a new one")
            on: Boolean(root.lang?.autoZone)
            onMoved: v => root.lang.setAutoZone(v)
        }
        Finder {
            kit: root.kit
            enabled: root.can && !root.lang?.autoZone
            icon: "globe"
            title: root.tr("Time zone")
            choices: (root.lang?.zones ?? []).map(z => ({ text: z.text, value: z.id }))
            value: root.clock.zone ?? ""
            otherText: root.clock.zone ?? ""
            onPicked: v => root.lang.setZone(v)
        }
    }

    Group {
        kit: root.kit
        visible: root.options !== null
        title: root.tr("In the bar")

        Choice {
            kit: root.kit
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
        Repeater {
            model: [["seconds", root.tr("Seconds")], ["hours12", root.tr("12-hour clock")], ["weekday", root.tr("Day of the week")]]

            Toggle {
                id: option

                required property var modelData

                kit: root.kit
                title: option.modelData[1]
                on: Boolean(root.options?.get(option.modelData[0]))
                onMoved: v => root.options.set(option.modelData[0], v)
            }
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Other places")

        Repeater {
            model: root.lang?.clocks ?? []

            Line {
                id: more

                required property string modelData
                readonly property date there: root.lang.dateIn(more.modelData, root.now)
                readonly property bool inBar: root.options?.get("secondZone") === more.modelData

                kit: root.kit
                icon: "schedule"
                title: `${root.timeText(more.there)}  ${root.lang.zoneName(more.modelData)}`
                sub: more.there.toLocaleDateString(root.words, "dddd, d MMMM")
                actions: [
                    ...(root.options ? [{ text: more.inBar ? root.tr("Hide in the bar") : root.tr("Show in the bar"), run: () => root.options.set("secondZone", more.inBar ? "" : more.modelData) }] : []),
                    {
                        text: root.tr("Remove"),
                        run: () => {
                            if (more.inBar)
                                root.options.set("secondZone", "");
                            root.lang.removeClock(more.modelData);
                        }
                    }
                ]
            }
        }
        Finder {
            kit: root.kit
            icon: "add_circle"
            title: root.tr("Add a clock")
            otherText: root.tr("The time in another place")
            verb: root.tr("Add")
            choices: (root.lang?.zones ?? []).filter(z => !root.lang.clocks.includes(z.id)).map(z => ({ text: z.text, value: z.id }))
            onPicked: v => root.lang.addClock(v)
        }
    }
}
