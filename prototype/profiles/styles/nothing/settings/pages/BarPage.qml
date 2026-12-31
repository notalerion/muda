// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."

// The options of services.taskbar that fit the bar of this style
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var options: root.services?.taskbar ?? null
    readonly property bool floating: (root.options?.get("shape") ?? "full") !== "full"
    // The situations that are being changed, together
    property var chosen: ["desktop"]
    readonly property string lookNow: root.same("look") ?? ""

    // The value they share, or undefined
    function same(kind: string): var {
        const all = root.chosen.map(s => root.options?.get(`${kind}.${s}`));
        return all.every(v => v === all[0]) ? all[0] : undefined;
    }

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    component Switch: Toggle {
        id: row

        required property string key

        kit: root.kit
        on: Boolean(root.options?.get(row.key))
        onMoved: on => root.options.set(row.key, on)
    }

    component Pick: Choice {
        id: pick

        required property string key

        kit: root.kit
        value: root.options?.get(pick.key)
        onPicked: value => root.options.set(pick.key, value)
    }

    component Amount: Level {
        id: amount

        required property string key
        property string unit: " px"
        readonly property var range: root.options?.ranges[amount.key.split(".")[0]] ?? [0, 100]
        readonly property real span: amount.range[1] - amount.range[0]

        signal picked(value: int)

        kit: root.kit
        level: ((root.options?.get(amount.key) ?? 0) - amount.range[0]) / amount.span
        words: part => Math.round(amount.range[0] + part * amount.span) + amount.unit.trim()
        onMoved: part => amount.picked(Math.round(amount.range[0] + part * amount.span))
        onPicked: value => root.options.set(amount.key, value)
    }

    component Again: ResetPill {
        property var parts: []

        kit: root.kit
        usable: parts.some(g => root.options?.touched(g))
        onClicked: parts.forEach(g => root.options.reset(g))
    }

    Group {
        kit: root.kit
        title: root.tr("Look")

        Several {
            kit: root.kit
            title: root.tr("When")
            choices: [
                { text: root.tr("Desktop"), value: "desktop" },
                { text: root.tr("A window is open"), value: "window" },
                { text: root.tr("A window is maximized"), value: "maximised" },
                { text: root.tr("The launcher is open"), value: "start" },
                { text: root.tr("Task view is open"), value: "taskView" },
                { text: root.tr("Battery saver is on"), value: "saver" }
            ]
            values: root.chosen
            onPicked: values => root.chosen = values
        }
        Choice {
            kit: root.kit
            title: root.tr("Look")
            value: root.same("look")
            // This style has no blur
            otherText: root.lookNow === "" ? root.tr("Different ones") : root.tr("Normal")
            onPicked: value => root.options.setFor("look", root.chosen, value)
            choices: [
                { text: root.tr("Same as desktop"), value: "same" },
                { text: root.tr("Normal"), value: "normal" },
                { text: root.tr("Clear"), value: "clear" },
                { text: root.tr("Transparent with color"), value: "tint" },
                { text: root.tr("Opaque"), value: "opaque" }
            ].filter(c => c.value !== "same" || !root.chosen.includes("desktop"))
        }
        Entry {
            visible: ["tint", "opaque", "blur"].includes(root.lookNow)
            kit: root.kit
            title: root.tr("Color")
            hint: "#000000"
            text: root.options?.get(`color.${root.chosen[0]}`) ?? ""
            wrong: !/^#[0-9a-f]{6}$/i.test(text)
            onAccepted: root.options.setFor("color", root.chosen, text.toLowerCase())
        }
        Amount {
            visible: ["tint", "blur"].includes(root.lookNow)
            key: `strength.${root.chosen[0]}`
            onPicked: value => root.options.setFor("strength", root.chosen, value)
            title: root.tr("Strength of the color")
            unit: "%"
        }
        Switch {
            key: "line"
            title: root.tr("Line at the edge")
        }
        Again {
            parts: ["look"]
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Shape")

        Pick {
            key: "barAt"
            title: root.tr("Edge of the screen")
            choices: [
                { text: root.tr("Left"), value: "left" },
                { text: root.tr("Top"), value: "top" }
            ]
        }
        Toggle {
            kit: root.kit
            title: root.tr("Floating")
            on: root.floating
            onMoved: on => root.options.set("shape", on ? "floating" : "full")
        }
        Pick {
            key: "height"
            title: root.tr("Height")
            choices: [
                { text: root.tr("Small"), value: "small" },
                { text: root.tr("Normal"), value: "normal" },
                { text: root.tr("Large"), value: "large" }
            ]
        }
        Amount {
            visible: root.floating
            key: "radius"
            title: root.tr("Corner radius")
        }
        Amount {
            visible: root.floating
            key: "margin"
            title: root.tr("Distance from the edge")
        }
        Again {
            parts: ["shape"]
        }
    }

    Group {
        visible: Quickshell.screens.length > 1
        kit: root.kit
        title: root.tr("Screens")

        Repeater {
            model: Quickshell.screens

            Toggle {
                id: screenRow

                required property var modelData
                readonly property var away: root.options?.get("hiddenScreens") ?? []

                kit: root.kit
                title: screenRow.modelData.name
                sub: screenRow.modelData.model
                on: !screenRow.away.includes(screenRow.modelData.name)
                // One stays
                enabled: !screenRow.on || Quickshell.screens.filter(s => !screenRow.away.includes(s.name)).length > 1
                onMoved: on => root.options.set("hiddenScreens", on ? screenRow.away.filter(n => n !== screenRow.modelData.name) : [...screenRow.away, screenRow.modelData.name])
            }
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Deck")

        Several {
            kit: root.kit
            title: root.tr("Parts")
            choices: [
                { text: root.tr("Clock"), value: "clock" },
                { text: root.tr("Weather"), value: "weather" },
                { text: root.tr("Performance"), value: "perf" },
                { text: root.tr("Network"), value: "net" },
                { text: root.tr("Music"), value: "media" }
            ]
            values: root.options?.get("deck") ?? []
            onPicked: values => root.options.set("deck", values)
        }
        Switch {
            key: "deckHover"
            title: root.tr("Open at the lower edge")
            sub: root.tr("When the pointer rests there; Super + Shift + D always opens it")
        }
        Again {
            parts: ["deck"]
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Clock and parts")

        Switch {
            key: "programs"
            title: root.tr("Running programs")
            sub: root.tr("Point at one to see its windows")
        }
        Toggle {
            kit: root.kit
            visible: Boolean(root.options?.get("programs"))
            title: root.tr("Only this desktop")
            sub: root.tr("Leave out programs whose windows are on another one")
            on: root.services?.multitasking?.get("taskbarWindows") === "current"
            onMoved: on => root.services.multitasking.set("taskbarWindows", on ? "current" : "all")
        }
        Switch {
            key: "seconds"
            title: root.tr("Seconds")
            sub: root.tr("Uses more power")
        }
        Switch {
            key: "hours12"
            title: root.tr("12-hour clock")
        }
        Switch {
            key: "clipboard"
            title: root.tr("Clipboard history")
        }
        Again {
            parts: ["clock"]
        }
    }
}
