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

    readonly property var service: root.services?.displays ?? null
    readonly property var screens: root.service?.list ?? []
    readonly property var screen: root.screens.find(s => s.name === root.chosen) ?? root.screens[0] ?? null
    readonly property var light: (root.sys?.screens ?? []).find(s => s.name === root.screen?.name)?.brightness ?? null
    readonly property var system: root.services?.system ?? null
    readonly property string main: root.service?.main ?? ""
    property string chosen: ""
    // Screens as they were dragged, not applied yet
    property var draft: null
    readonly property var shown: root.draft ?? root.screens.map(s => Object.assign({}, s, root.service.size(s)))

    onScreensChanged: root.draft = null

    function drop(name: string, x: real, y: real): void {
        root.draft = root.service.settle(root.shown.map(s => s.name === name ? Object.assign({}, s, { x, y }) : s), root.screens.length > 1 && name === root.main ? root.screens.find(s => s.name !== name).name : root.main);
    }

    function place(): void {
        const parts = {};
        for (const s of root.draft)
            parts[s.name] = { x: s.x, y: s.y };
        root.service.change(parts, root.main);
    }

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    Group {
        kit: root.kit
        title: root.tr("Display")

        // The answer that is waited for comes first
        Line {
            visible: Boolean(root.service?.asking)
            kit: root.kit
            title: root.tr("Keep these display settings?")
            sub: root.tr("Reverting to previous display settings in %1 seconds.").arg(root.service?.left ?? 0)
            actions: [
                { text: root.tr("Keep changes"), run: () => root.service.keep() },
                { text: root.tr("Revert"), run: () => root.service.revert() }
            ]
        }
        ScreenMap {
            width: parent?.width ?? 0
            page: root
        }
        Line {
            visible: root.draft !== null
            kit: root.kit
            title: root.tr("New arrangement")
            actions: [
                { text: root.tr("Apply"), run: () => root.place() },
                { text: root.tr("Cancel"), run: () => root.draft = null }
            ]
        }
        Line {
            kit: root.kit
            title: root.screen ? root.screen.model || root.screen.name : root.tr("No display found")
            value: root.screen?.model ? root.screen.name : ""
            actions: root.screen ? [{ text: root.tr("Identify"), run: () => root.service.identify() }] : []
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Multiple displays")
        visible: root.screens.length > 1

        Toggle {
            kit: root.kit
            title: root.tr("Make this my main display")
            enabled: !on
            on: root.screen?.name === root.main
            onMoved: root.service.setMain(root.screen.name)
        }
        Toggle {
            kit: root.kit
            title: root.tr("Open programs on the display where they were closed")
            on: Boolean(root.service?.get("remember"))
            onMoved: v => root.service.set("remember", v)
        }
        Toggle {
            kit: root.kit
            title: root.tr("Hold dragged windows at the edge between displays")
            on: Boolean(root.service?.get("hold"))
            onMoved: v => root.service.set("hold", v)
        }
        Choice {
            kit: root.kit
            title: root.tr("Show notifications and volume on")
            choices: [
                { text: root.tr("Main display"), value: "main" },
                { text: root.tr("Where I am working"), value: "focus" },
                { text: root.tr("All displays"), value: "all" }
            ]
            value: root.service?.get("popups") ?? null
            onPicked: v => root.service.set("popups", v)
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Scale & layout")

        Choice {
            kit: root.kit
            title: root.tr("Scale")
            sub: root.tr("Change the size of text, apps, and other items")
            enabled: Boolean(root.service?.free)
            choices: root.service?.scales(root.screen) ?? []
            value: root.service?.current(root.screen, "scale") ?? null
            onPicked: v => root.service.pick(root.screen, "scale", v, root.main)
        }
        Choice {
            kit: root.kit
            title: root.tr("Display resolution")
            sub: root.tr("Adjust the resolution to fit your connected display")
            enabled: Boolean(root.service?.free)
            choices: root.service?.resolutions(root.screen) ?? []
            value: root.service?.current(root.screen, "resolution") ?? null
            onPicked: v => root.service.pick(root.screen, "resolution", v, root.main)
        }
        Choice {
            kit: root.kit
            title: root.tr("Refresh rate")
            sub: root.tr("A higher rate gives smoother motion")
            enabled: Boolean(root.service?.free)
            choices: root.service?.rates(root.screen) ?? []
            value: root.service?.current(root.screen, "rate") ?? null
            onPicked: v => root.service.pick(root.screen, "rate", v, root.main)
        }
        Choice {
            kit: root.kit
            title: root.tr("Display orientation")
            enabled: Boolean(root.service?.free)
            choices: root.service?.turns ?? []
            value: root.service?.current(root.screen, "orientation") ?? null
            onPicked: v => root.service.pick(root.screen, "orientation", v, root.main)
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Brightness & color")
        visible: bright.visible || night.visible

        SliderRow {
            id: bright

            width: parent?.width ?? 0
            kit: root.kit
            visible: root.light?.brightness > 0
            control: QtObject {
                readonly property bool enabled: true
                readonly property string icon: "brightness"
                readonly property string label: root.tr("Brightness")
                readonly property real value: root.light?.brightness || 0
                readonly property string valueLabel: Math.round(value * 100) + "%"

                function moved(v: real): void {
                    root.light.setBrightness(Math.max(0.01, v));
                }
            }
        }
        Toggle {
            id: night

            kit: root.kit
            visible: Boolean(root.system?.hasNightLight)
            title: root.tr("Night light")
            on: Boolean(root.system?.nightLight)
            onMoved: v => root.system.setNightLight(v)
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Desktops")

        Item {
            width: parent?.width ?? 0
            height: ways.height + 12

            DesktopWays {
                id: ways

                x: 12
                y: 6
                width: parent.width - 24
                kit: root.kit
                value: root.services?.multitasking?.get("desktops") ?? "separate"
                onPicked: value => root.services.multitasking.set("desktops", value)
            }
        }
    }
}
