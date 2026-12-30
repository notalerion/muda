// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects

Page {
    id: root

    readonly property var power: root.services?.power ?? null
    readonly property bool battery: Boolean(root.power?.hasBattery)
    readonly property var charge: root.services?.battery ?? null
    readonly property bool canSleep: Boolean(root.power?.canSuspend)
    readonly property bool canHibernate: Boolean(root.power?.canHibernate)
    // Without a battery there is one set of settings and no headings
    readonly property var sources: root.battery ? ["ac", "battery"] : ["ac"]
    property var holding: null

    function span(seconds: real): string {
        const minutes = Math.round(seconds / 60);
        if (minutes === 1)
            return root.tr("1 minute");
        if (minutes < 60)
            return root.tr("%1 minutes").arg(minutes);
        return minutes === 60 ? root.tr("1 hour") : root.tr("%1 hours").arg(Math.round(minutes / 6) / 10);
    }

    function remaining(seconds: real): string {
        const minutes = Math.round(seconds / 60);
        if (minutes < 60)
            return root.span(seconds);
        return root.tr("%1 hr %2 min").arg(Math.floor(minutes / 60)).arg(minutes % 60);
    }

    function clock(ms: real): string {
        return new Date(ms).toLocaleTimeString(Qt.locale(), Locale.ShortFormat);
    }

    onPowerChanged: hold()
    Component.onCompleted: root.charge?.refresh()
    Component.onDestruction: {
        if (root.holding)
            root.holding.holdReasons(false);
    }

    // Which windows keep the screen on is only looked up while this page is there
    function hold(): void {
        if (root.holding === root.power)
            return;
        if (root.holding)
            root.holding.holdReasons(false);
        root.holding = root.power;
        if (root.power)
            root.power.holdReasons(true);
    }

    // Battery

    Item {
        visible: root.battery
        width: root.width
        height: 84

        Label {
            id: percent

            page: root
            text: (root.power?.batteryPercent ?? 0) + "%"
            font.pixelSize: 48
            font.weight: Font.DemiBold
        }

        Item {
            id: cell

            x: percent.width + 20
            width: 48
            height: 48
            anchors.verticalCenter: percent.verticalCenter

            Image {
                id: picture

                anchors.fill: parent
                visible: false
                source: Qt.resolvedUrl("../../icons/" + (root.power?.charging ? "battery-charge" : root.power?.batteryPercent >= 95 ? "battery-full" : "battery-" + Math.min(9, Math.floor((root.power?.batteryPercent ?? 0) / 10))) + ".svg")
                sourceSize: Qt.size(96, 96)
            }

            MultiEffect {
                anchors.fill: picture
                source: picture
                brightness: 1
                colorization: 1
                colorizationColor: root.kit?.fg ?? "#ffffff"
            }
        }

        Label {
            page: root
            x: cell.x + cell.width + 24
            anchors.verticalCenter: percent.verticalCenter
            readonly property var reserve: root.power?.reserve ?? null

            visible: text !== ""
            text: [reserve?.on ? root.tr("Backup power") + ": " + reserve.leftText : (root.power?.secondsLeft ?? 0) > 0 ? (root.power?.charging ? root.tr("Fully charged in %1") : root.tr("%1 left")).arg(root.remaining(root.power?.secondsLeft ?? 0)) : "",
                reserve?.showReal && reserve.enabled ? root.tr("Really %1%").arg(reserve.realPercent) : ""].filter(Boolean).join("\n")
            soft: true
        }
    }

    // Charge limit

    ComboRow {
        page: root
        visible: Boolean(root.charge?.available)
        icon: "battery"
        title: root.tr("Smart charging")
        sub: root.charge?.once ? root.tr("Charging to 100% this time, then back to the limit") : root.charge?.resting ? root.tr("Plugged in, not charging: the limit is reached") : root.tr("A battery that is always plugged in lasts longer when it is not kept full")
        value: root.charge?.limit ?? 100
        otherText: root.charge?.limit > 0 ? root.charge.limit + "%" : ""
        choices: (root.charge?.choices ?? []).map(n => ({
                    text: n === 100 ? root.tr("Off: charge to 100%") : n === 0 ? root.tr("Limit chosen by the system") : n === 60 ? root.tr("60%: always plugged in") : n === 80 ? root.tr("80%: balanced (recommended)") : root.tr("Limit to %1%").arg(n),
                    value: n
                }))
        onPicked: v => root.charge.setLimit(v)
    }
    LinkRow {
        page: root
        visible: Boolean(root.charge?.limited) && Boolean(root.charge?.pluggedIn)
        arrow: false
        icon: "battery"
        title: root.tr("Charge to 100% once")
        sub: root.tr("Back to the limit when it is full or unplugged")

        PushButton {
            page: root
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            text: root.tr("Charge")
            onClicked: root.charge.fullOnce()
        }
    }
    Label {
        page: root
        visible: root.battery && root.charge?.way === "missing"
        width: root.width
        soft: true
        wrapMode: Text.Wrap
        text: root.tr("This battery can stop charging at a limit, but no program here can set it. The package asusctl does it on ASUS laptops.")
    }

    // Backup power

    Expander {
        page: root
        visible: Boolean(root.power?.reserve)
        icon: "battery"
        title: root.tr("Backup power")
        sub: root.power?.reserve?.on ? root.power.reserve.leftText : root.tr("When the battery shows 0%, a part kept back gives you time to save your work")
        value: root.power?.reserve?.enabled ? root.tr("On") : root.tr("Off")

        InnerSwitch {
            page: root
            title: root.tr("Keep a part of the battery back")
            sub: root.power?.reserve?.enabled ? root.tr("The charge you see leaves out the last %1% of the battery").arg(root.power.reserve.held) : root.tr("The charge you see is all there is")
            on: Boolean(root.power?.reserve?.enabled)
            onMoved: on => root.power.reserve.setEnabled(on)
        }
        InnerSwitch {
            page: root
            visible: Boolean(root.power?.reserve?.enabled)
            title: root.tr("Show the real charge as well")
            sub: root.tr("On this page, next to the charge")
            on: Boolean(root.power?.reserve?.showReal)
            onMoved: on => root.power.reserve.setShowReal(on)
        }
    }

    // Power mode

    ComboRow {
        page: root
        visible: Boolean(root.power?.hasProfiles)
        icon: "power_mode"
        title: root.tr("Power mode")
        sub: root.tr("Optimize your device based on power use and performance")
        value: root.power?.profile ?? "balanced"
        choices: [
            { text: root.tr("Best power efficiency"), value: "power-saver" },
            { text: root.tr("Balanced"), value: "balanced" },
            ...(root.power?.hasPerformanceProfile ? [{ text: root.tr("Best performance"), value: "performance" }] : [])
        ]
        onPicked: v => root.power.setProfile(v)
    }

    // Times

    Expander {
        page: root
        icon: "screen_sleep"
        title: root.canHibernate ? root.tr("Screen, sleep, & hibernate timeouts") : root.canSleep ? root.tr("Screen & sleep timeouts") : root.tr("Screen timeouts")
        sub: root.tr("Choose what happens when your device is idle for a specified time")
        open: true

        Repeater {
            model: root.sources

            Column {
                id: times

                required property string modelData

                width: parent.width
                z: kids.some(k => k.z > 0) ? 10 : 0
                readonly property var kids: [dim, off, lock, sleep, hibernate]

                InnerRow {
                    page: root
                    visible: root.battery
                    heading: true
                    title: times.modelData === "ac" ? root.tr("Plugged in") : root.tr("On battery")
                }
                TimeRow {
                    id: dim

                    source: times.modelData
                    key: "dim"
                    line: !root.battery
                    title: root.tr("Dim my screen after")
                }
                TimeRow {
                    id: off

                    source: times.modelData
                    key: "screenOff"
                    title: root.tr("Turn my screen off after")
                }
                TimeRow {
                    id: lock

                    source: times.modelData
                    key: "lock"
                    title: root.tr("Lock my device after")
                }
                TimeRow {
                    id: sleep

                    visible: root.canSleep
                    source: times.modelData
                    key: "sleep"
                    title: root.tr("Make my device sleep after")
                }
                TimeRow {
                    id: hibernate

                    visible: root.canHibernate
                    source: times.modelData
                    key: "hibernate"
                    title: root.tr("Make my device hibernate after")
                }
            }
        }
    }

    // Energy saver

    Expander {
        page: root
        visible: root.battery && Boolean(root.power?.hasProfiles)
        icon: "battery_saver"
        title: root.tr("Energy saver")
        sub: root.tr("Reduce power consumption and increase battery life")
        value: root.power?.profile === "power-saver" ? root.tr("On") : root.tr("Off")

        InnerCombo {
            page: root
            title: root.tr("Turn on automatically when battery level is at")
            value: root.power?.saverBelow ?? 0
            otherText: value + "%"
            choices: [
                { text: root.tr("Never"), value: 0 },
                ...[10, 20, 30, 40, 50].map(n => ({ text: n + "%", value: n })),
                { text: root.tr("Always"), value: 100 }
            ]
            onPicked: v => root.power.setSaverBelow(v)
        }
    }

    // Buttons and lid

    Expander {
        page: root
        icon: "button_controls"
        title: root.power?.hasLid ? root.tr("Lid, power & sleep button controls") : root.tr("Power & sleep button controls")
        sub: root.tr("Choose what happens when you interact with your device's physical controls")

        Repeater {
            model: root.sources

            Column {
                id: controls

                required property string modelData

                width: parent.width
                z: kids.some(k => k.z > 0) ? 10 : 0
                readonly property var kids: [press, sleepPress, lid]

                InnerRow {
                    page: root
                    visible: root.battery
                    heading: true
                    title: controls.modelData === "ac" ? root.tr("Plugged in") : root.tr("On battery")
                }
                ActionRow {
                    id: press

                    source: controls.modelData
                    key: "powerButton"
                    line: !root.battery
                    title: root.tr("Pressing the power button will make my PC")
                }
                ActionRow {
                    id: sleepPress

                    source: controls.modelData
                    key: "sleepButton"
                    title: root.tr("Pressing the sleep button will make my PC")
                }
                ActionRow {
                    id: lid

                    visible: Boolean(root.power?.hasLid)
                    source: controls.modelData
                    key: "lidClosed"
                    title: root.tr("Closing the lid will make my PC")
                    sub: root.tr("Does nothing while another screen is connected")
                }
            }
        }
    }

    // Keep awake

    Expander {
        page: root
        icon: "coffee"
        title: root.tr("Keep awake")
        sub: root.tr("Keep the screen on and the device awake for a while")
        value: !root.power?.awake ? root.tr("Off") : root.power.awakeUntil > 0 ? root.tr("Until %1").arg(root.clock(root.power.awakeUntil)) : root.tr("On")
        open: (root.power?.awakeReasons?.length ?? 0) > 0

        InnerCombo {
            page: root
            title: root.tr("Keep my device awake")
            // A running time is no choice of the list; its end is shown instead
            value: !root.power?.awake ? -1 : root.power.awakeByHand && !root.power.awakeUntil ? 0 : null
            otherText: root.power?.awakeUntil > 0 ? root.tr("Until %1").arg(root.clock(root.power.awakeUntil)) : root.tr("While %1 runs").arg(root.power?.awakeProgram ?? "")
            choices: [
                { text: root.tr("Off"), value: -1 },
                { text: root.tr("30 minutes"), value: 30 },
                { text: root.tr("1 hour"), value: 60 },
                { text: root.tr("2 hours"), value: 120 },
                { text: root.tr("Until I turn it off"), value: 0 }
            ]
            onPicked: v => root.power.keepAwake(v)
        }

        InnerRow {
            page: root
            title: root.tr("Until a time")
            sub: root.tr("Today or tomorrow, such as 18:30")

            Field {
                id: until

                anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                page: root
                width: 110
                hint: "18:30"
                input.maximumLength: 5
                input.onTextEdited: until.wrong = false
                onAccepted: {
                    until.wrong = !root.power.keepAwakeUntil(until.text);
                    if (!until.wrong)
                        until.text = "";
                }
            }
        }
        InnerSwitch {
            page: root
            title: root.tr("Keep the screen on")
            sub: root.tr("Off: it may go dark and lock while everything goes on")
            on: Boolean(root.power?.awakeScreen)
            onMoved: on => root.power.setAwake("screen", on)
        }
        InnerSwitch {
            page: root
            visible: Boolean(root.power?.hasLid)
            title: root.tr("With the lid closed too")
            sub: root.tr("Locks and goes dark, but does not sleep")
            on: Boolean(root.power?.awakeLid)
            onMoved: on => root.power.setAwake("lid", on)
        }
        InnerCombo {
            page: root
            visible: root.battery
            title: root.tr("Ends when the battery is at")
            value: root.power?.awakeFloor ?? 15
            choices: [10, 15, 20, 30, 50].map(n => ({ text: n + "%", value: n }))
            onPicked: v => root.power.setAwake("floor", v)
        }
        InnerRow {
            page: root
            height: 58
            title: root.tr("While a program runs")
            sub: root.tr("Names with commas; Enter saves")

            Field {
                anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                page: root
                width: 248
                hint: "rsync, blender"
                text: (root.power?.awakePrograms ?? []).join(", ")
                onAccepted: root.power.setAwake("programs", text)
            }
        }
        InnerCombo {
            page: root
            visible: choices.length > 0
            title: root.tr("Add an open program")
            choices: (root.power?.openPrograms ?? []).filter(n => !root.power.awakePrograms.includes(n)).map(n => ({ text: n, value: n }))
            otherText: root.tr("Choose")
            onPicked: v => root.power.setAwake("programs", [...root.power.awakePrograms, v].join(","))
        }

        InnerRow {
            page: root
            visible: (root.power?.awakeReasons?.length ?? 0) > 0
            heading: true
            title: root.tr("Keeping this device awake now")
        }

        Repeater {
            model: root.power?.awakeReasons ?? []

            InnerRow {
                required property var modelData
                required property int index

                page: root
                line: index > 0
                title: modelData.kind === "user" ? root.tr("You, with Keep awake") : modelData.name || root.tr("Unknown app")
                sub: modelData.kind === "media" ? [root.tr("Playing"), modelData.detail].filter(Boolean).join(" · ") : modelData.detail
            }
        }
    }

    component TimeRow: InnerCombo {
        required property string source
        required property string key
        readonly property int seconds: root.power?.plans?.[source]?.[key] ?? 0

        page: root
        value: seconds
        otherText: root.span(seconds)
        choices: [60, 120, 180, 300, 600, 900, 1200, 1500, 1800, 2700, 3600, 7200, 10800, 14400, 18000, 0].map(s => ({
                    text: s > 0 ? root.span(s) : root.tr("Never"),
                    value: s
                }))
        onPicked: v => root.power.setPlan(source, key, v)
    }

    component ActionRow: InnerCombo {
        required property string source
        required property string key

        page: root
        value: root.power?.plans?.[source]?.[key] ?? "nothing"
        otherText: value === "sleep" ? root.tr("Sleep") : root.tr("Hibernate")
        choices: [
            { text: root.tr("Do nothing"), value: "nothing" },
            { text: root.tr("Turn off the screen"), value: "screenOff" },
            { text: root.tr("Lock"), value: "lock" },
            ...(root.canSleep ? [{ text: root.tr("Sleep"), value: "sleep" }] : []),
            ...(root.canHibernate ? [{ text: root.tr("Hibernate"), value: "hibernate" }] : []),
            { text: root.tr("Shut down"), value: "shutdown" }
        ]
        onPicked: v => root.power.setPlan(source, key, v)
    }
}
