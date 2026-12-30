// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var power: root.services?.power ?? null
    readonly property bool battery: Boolean(root.power?.hasBattery)
    readonly property var charge: root.services?.battery ?? null
    readonly property bool canSleep: Boolean(root.power?.canSuspend)
    readonly property bool canHibernate: Boolean(root.power?.canHibernate)
    property var holding: null

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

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

    function hold(): void {
        if (root.holding === root.power)
            return;
        if (root.holding)
            root.holding.holdReasons(false);
        root.holding = root.power;
        if (root.power)
            root.power.holdReasons(true);
    }

    // Battery: the number in dots, and twenty segments
    Rectangle {
        visible: root.battery
        width: root.width
        height: 118
        radius: root.kit?.cardRadius ?? 16
        color: root.kit?.cardColor ?? "#0e0e0e"
        border.width: 1
        border.color: root.kit?.cardBorderColor ?? "#262626"

        Text {
            x: 18
            y: 14
            text: (root.power?.batteryPercent ?? 0) + "%"
            color: root.kit?.fg ?? "#f2f2f2"
            font {
                family: root.kit?.dotFont ?? "Doto"
                pixelSize: 44
                weight: Font.Black
                variableAxes: ({ "ROND": 100, "wght": 900 })
            }
        }

        Text {
            anchors.right: parent.right
            anchors.rightMargin: 18
            y: 34
            text: {
                const left = root.power?.secondsLeft ?? 0;
                const reserve = root.power?.reserve;
                if (reserve?.on)
                    return reserve.leftText;
                if (reserve?.showReal && reserve.enabled)
                    return root.tr("Really %1%").arg(reserve.realPercent);
                if (root.charge?.resting)
                    return root.tr("Plugged in, not charging");
                if (root.power?.charging)
                    return left > 0 ? root.tr("Full in %1").arg(root.remaining(left)) : root.tr("Charging");
                return left > 0 ? root.tr("%1 left").arg(root.remaining(left)) : root.tr("On battery");
            }
            color: root.kit?.subfg ?? "#8c8c8c"
            font.family: root.kit?.monoFont ?? "Space Mono"
            font.pixelSize: 12
        }

        Row {
            x: 18
            y: 84
            spacing: 4

            Repeater {
                model: 20

                Rectangle {
                    required property int index
                    readonly property bool lit: index < Math.ceil((root.power?.batteryPercent ?? 0) / 5)

                    width: (root.width - 36 - 19 * 4) / 20
                    height: 14
                    radius: 3
                    color: !lit ? (root.kit?.navActive ?? "#1a1a1a") : (root.power?.batteryPercent ?? 0) <= (root.power?.saverBelow ?? 20) ? (root.kit?.accent ?? "#d71921") : (root.kit?.fg ?? "#f2f2f2")
                }
            }
        }
    }

    Group {
        kit: root.kit
        z: 2
        visible: Boolean(root.charge?.available)
        title: root.tr("Charging")

        Choice {
            kit: root.kit
            title: root.tr("Charge limit")
            sub: root.charge?.once ? root.tr("To 100% this time, then back to the limit") : root.tr("Lasts longer when it is not kept full")
            value: root.charge?.once ? 101 : root.charge?.limit ?? 100
            otherText: root.charge?.limit > 0 ? root.charge.limit + "%" : root.tr("On")
            choices: [
                ...(root.charge?.choices ?? []).map(n => ({ text: n === 100 ? root.tr("Off") : n === 0 ? root.tr("Limit chosen by the system") : n + "%", value: n })),
                ...((root.charge?.limited && root.charge?.pluggedIn) || root.charge?.once ? [{ text: root.tr("100% once"), value: 101 }] : [])
            ]
            onPicked: v => v === 101 ? root.charge.fullOnce() : root.charge.setLimit(v)
        }
    }

    Text {
        visible: root.battery && root.charge?.way === "missing"
        width: root.width
        wrapMode: Text.Wrap
        text: root.tr("This battery can stop charging at a limit, but no program here can set it. The package asusctl does it on ASUS laptops.")
        color: root.kit?.subfg ?? "#8c8c8c"
        font.family: root.kit?.monoFont ?? "Space Mono"
        font.pixelSize: 12
    }

    Group {
        kit: root.kit
        visible: Boolean(root.power?.hasProfiles)
        title: root.tr("Power mode")

        Choice {
            kit: root.kit
            title: root.tr("Mode")
            sub: root.tr("Less power or more speed")
            value: root.power?.profile ?? "balanced"
            choices: [
                { text: root.tr("Saver"), value: "power-saver" },
                { text: root.tr("Balanced"), value: "balanced" },
                ...(root.power?.hasPerformanceProfile ? [{ text: root.tr("Performance"), value: "performance" }] : [])
            ]
            onPicked: v => root.power.setProfile(v)
        }

        Choice {
            kit: root.kit
            visible: root.battery
            title: root.tr("Saver turns on at")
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

    Group {
        kit: root.kit
        visible: Boolean(root.power?.reserve)
        title: root.tr("Backup power")

        Toggle {
            kit: root.kit
            title: root.tr("Keep a part of the battery back")
            sub: root.power?.reserve?.enabled ? root.tr("The charge you see leaves out the last %1%. At 0% it gives you time to save your work").arg(root.power.reserve.held) : root.tr("The charge you see is all there is")
            on: Boolean(root.power?.reserve?.enabled)
            onMoved: on => root.power.reserve.setEnabled(on)
        }

        Toggle {
            kit: root.kit
            visible: Boolean(root.power?.reserve?.enabled)
            title: root.tr("Show the real charge as well")
            on: Boolean(root.power?.reserve?.showReal)
            onMoved: on => root.power.reserve.setShowReal(on)
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Keep awake")
        z: 1

        Choice {
            kit: root.kit
            title: root.tr("Keep awake")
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

        Entry {
            id: until

            kit: root.kit
            title: root.tr("Until a time, today or tomorrow")
            hint: "18:30"
            input.maximumLength: 5
            input.onTextEdited: until.wrong = false
            onAccepted: {
                until.wrong = !root.power.keepAwakeUntil(until.text);
                if (!until.wrong)
                    until.text = "";
            }
        }

        Toggle {
            kit: root.kit
            title: root.tr("Keep the screen on")
            sub: root.tr("Off: it may go dark and lock while everything goes on")
            on: Boolean(root.power?.awakeScreen)
            onMoved: on => root.power.setAwake("screen", on)
        }

        Toggle {
            kit: root.kit
            visible: Boolean(root.power?.hasLid)
            title: root.tr("With the lid closed too")
            sub: root.tr("Locks and goes dark, but does not sleep")
            on: Boolean(root.power?.awakeLid)
            onMoved: on => root.power.setAwake("lid", on)
        }

        Choice {
            kit: root.kit
            visible: root.battery
            title: root.tr("Ends when the battery is at")
            value: root.power?.awakeFloor ?? 15
            choices: [10, 15, 20, 30, 50].map(n => ({ text: n + "%", value: n }))
            onPicked: v => root.power.setAwake("floor", v)
        }

        Entry {
            kit: root.kit
            title: root.tr("While one of these runs")
            hint: "rsync, blender"
            text: (root.power?.awakePrograms ?? []).join(", ")
            onAccepted: root.power.setAwake("programs", text)
        }

        Choice {
            kit: root.kit
            visible: choices.length > 0
            title: root.tr("Add an open program")
            otherText: root.tr("Choose")
            choices: (root.power?.openPrograms ?? []).filter(n => !root.power.awakePrograms.includes(n)).map(n => ({ text: n, value: n }))
            onPicked: v => root.power.setAwake("programs", [...root.power.awakePrograms, v].join(","))
        }

        Repeater {
            model: root.power?.awakeReasons ?? []

            InfoRow {
                id: reason

                required property var modelData

                width: parent.width
                kit: root.kit
                control: QtObject {
                    readonly property string label: reason.modelData.kind === "user" ? root.tr("You, with Keep awake") : reason.modelData.name || root.tr("Unknown app")
                    readonly property string subtext: reason.modelData.detail
                    readonly property string value: root.tr("Awake")
                }
            }
        }
    }

    Repeater {
        model: root.battery ? ["ac", "battery"] : ["ac"]

        Column {
            id: set

            required property string modelData
            readonly property string where: !root.battery ? "" : modelData === "ac" ? root.tr("Plugged in") : root.tr("On battery")
            readonly property var plan: root.power?.plans?.[modelData] ?? ({})

            width: root.width
            spacing: 18

            Group {
                kit: root.kit
                z: 1
                title: [set.where, root.tr("When idle")].filter(Boolean).join(" · ")

                Repeater {
                    model: [
                        { key: "dim", title: root.tr("Dim the screen after") },
                        { key: "screenOff", title: root.tr("Screen off after") },
                        { key: "lock", title: root.tr("Lock after") },
                        ...(root.canSleep ? [{ key: "sleep", title: root.tr("Sleep after") }] : []),
                        ...(root.canHibernate ? [{ key: "hibernate", title: root.tr("Hibernate after") }] : [])
                    ]

                    Choice {
                        required property var modelData

                        kit: root.kit
                        title: modelData.title
                        value: set.plan[modelData.key] ?? 0
                        otherText: root.span(value)
                        choices: [60, 120, 180, 300, 600, 900, 1200, 1800, 2700, 3600, 7200, 10800, 18000, 0].map(s => ({
                                    text: s > 0 ? root.span(s) : root.tr("Never"),
                                    value: s
                                }))
                        onPicked: v => root.power.setPlan(set.modelData, modelData.key, v)
                    }
                }
            }

            Group {
                kit: root.kit
                title: [set.where, root.power?.hasLid ? root.tr("Buttons and lid") : root.tr("Buttons")].filter(Boolean).join(" · ")

                Repeater {
                    model: [
                        { key: "powerButton", title: root.tr("Power button"), sub: "" },
                        { key: "sleepButton", title: root.tr("Sleep button"), sub: "" },
                        ...(root.power?.hasLid ? [{ key: "lidClosed", title: root.tr("Closing the lid"), sub: root.tr("Does nothing while another screen is connected") }] : [])
                    ]

                    Choice {
                        required property var modelData

                        kit: root.kit
                        title: modelData.title
                        sub: modelData.sub
                        value: set.plan[modelData.key] ?? "nothing"
                        otherText: value === "sleep" ? root.tr("Sleep") : root.tr("Hibernate")
                        choices: [
                            { text: root.tr("Do nothing"), value: "nothing" },
                            { text: root.tr("Screen off"), value: "screenOff" },
                            { text: root.tr("Lock"), value: "lock" },
                            ...(root.canSleep ? [{ text: root.tr("Sleep"), value: "sleep" }] : []),
                            ...(root.canHibernate ? [{ text: root.tr("Hibernate"), value: "hibernate" }] : []),
                            { text: root.tr("Shut down"), value: "shutdown" }
                        ]
                        onPicked: v => root.power.setPlan(set.modelData, modelData.key, v)
                    }
                }
            }
        }
    }
}
