// SPDX-License-Identifier: GPL-3.0-or-later
// From: pages/DisplayPage.qml of the style nothing, now with the rows every style draws
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

RowsPage {
    id: root

    readonly property var kit: SettingsKit.kit
    readonly property var service: SettingsKit.services?.displays ?? null
    readonly property var rotation: SettingsKit.services?.rotation ?? null
    readonly property var roomLight: SettingsKit.services?.roomLight ?? null
    readonly property var brightness: SettingsKit.services?.brightness ?? null
    readonly property var nightLight: SettingsKit.services?.nightLight ?? null
    readonly property var multitasking: SettingsKit.services?.multitasking ?? null
    readonly property var screens: root.service?.list ?? []
    readonly property var screen: root.screens.find(s => s.name === root.chosen) ?? root.screens[0] ?? null
    readonly property string main: root.service?.main ?? ""
    readonly property bool free: Boolean(root.service?.free) && root.screen !== null
    readonly property bool dims: root.screen !== null && Boolean(root.brightness?.canSet(root.screen.name))
    readonly property bool warms: Boolean(root.nightLight?.there)
    property string chosen: ""
    // Screens as they were dragged, not applied yet
    property var draft: null
    readonly property var shown: root.draft ?? root.service?.sized ?? []

    onScreensChanged: root.draft = null

    function drop(name: string, x: real, y: real): void {
        root.draft = root.service.moved(root.shown, name, x, y);
    }

    function shapeRow(what: string, text: string, about: string, choices: var): var {
        return {
            text, about, off: () => !root.free, choices: () => root.screen ? choices() : [],
            get: () => root.screen ? root.service.current(root.screen, what) : null, set: value => root.service.pick(root.screen, what, value, root.main)
        };
    }

    title: Tr.tr("Display")

    Connections {
        target: root.service

        function onAskingChanged(): void {
            if (root.service.asking)
                root.flickable.contentY = -root.flickable.topMargin;
        }
    }

    SettingRows {
        visible: Boolean(root.service?.asking)
        first: true
        table: [
            {
                icon: "help", text: Tr.tr("Keep these display settings?"),
                about: () => Tr.trN("Reverting to previous display settings in %n second.", "Reverting to previous display settings in %n seconds.", root.service?.left ?? 0),
                actions: () => [{ text: Tr.tr("Revert"), run: () => root.service.revert() }, { text: Tr.tr("Keep changes"), run: () => root.service.keep() }]
            }
        ]
    }

    NoteText {
        text: root.screens.length > 1 ? Tr.tr("Select a display to change its settings. Drag displays to arrange them.") : ""
    }

    ScreenMap {
        visible: root.screens.length > 0
        page: root
    }

    SettingRows {
        first: true
        table: [
            {
                icon: "dashboard", text: Tr.tr("New arrangement"),
                shown: () => root.draft !== null,
                actions: () => [{ text: Tr.tr("Cancel"), run: () => root.draft = null }, { text: Tr.tr("Apply"), run: () => root.service.place(root.draft) }]
            },
            {
                icon: "monitor",
                text: () => root.screen ? (root.screens.length > 1 ? `${root.screens.indexOf(root.screen) + 1}: ` : "") + (root.screen.model || root.screen.name) : Tr.tr("No display found"),
                value: () => root.screen?.model ? root.screen.name : "",
                actions: () => root.screen ? [{ text: Tr.tr("Identify"), run: () => root.service.identify() }] : []
            }
        ]
    }

    SettingRows {
        title: Tr.tr("Scale & layout")
        table: [
            { note: () => root.service && !root.service.free ? Tr.tr("Extend the displays (Super + P) to change these") : "" },
            root.shapeRow("scale", Tr.tr("Scale"), Tr.tr("Change the size of text, apps, and other items"), () => root.service.scales(root.screen)),
            root.shapeRow("resolution", Tr.tr("Display resolution"), Tr.tr("Adjust the resolution to fit your connected display"), () => root.service.resolutions(root.screen)),
            root.shapeRow("rate", Tr.tr("Refresh rate"), Tr.tr("A higher rate gives smoother motion"), () => root.service.rates(root.screen)),
            root.shapeRow("orientation", Tr.tr("Display orientation"), "", () => root.service.turns),
            {
                icon: "apps", text: Tr.tr("Older programs"), about: Tr.tr("Choose Enlarged if one is too small. Holds after the program is opened again"),
                shown: () => root.service?.scaledX11, choices: () => root.service?.x11Ways,
                get: () => root.service?.get("sharpX11"), set: value => root.service.set("sharpX11", value)
            },
            {
                icon: "monitor", text: Tr.tr("Keep the screen as it is"), about: Tr.tr("It does not turn with the computer"),
                shown: () => Boolean(root.rotation?.there) && root.screen?.name === root.rotation.panel,
                get: () => root.rotation?.held, set: on => root.rotation.setHeld(on)
            }
        ]
    }

    SettingRows {
        visible: root.screens.length > 1
        title: Tr.tr("Multiple displays")
        table: [
            {
                icon: "monitor", text: Tr.tr("Make this my main display"), about: Tr.tr("Programs without a place of their own open here"),
                off: () => root.screen?.name === root.main,
                get: () => root.screen !== null && root.screen.name === root.main, set: on => root.service.setMain(root.screen.name)
            },
            { icon: "open", text: Tr.tr("Open programs on the display where they were closed"), get: () => root.service?.get("remember"), set: on => root.service.set("remember", on) },
            { icon: "monitor", text: Tr.tr("Hold dragged windows at the edge between displays"), get: () => root.service?.get("hold"), set: on => root.service.set("hold", on) },
            {
                icon: "mouse", text: Tr.tr("Ease pointer movement between displays"), about: Tr.tr("It goes on where the edges of two displays do not meet"),
                get: () => root.service?.get("crossEdges"), set: on => root.service.set("crossEdges", on)
            },
            {
                icon: "notifications", text: Tr.tr("Show notifications and volume on"),
                choices: [{ text: Tr.tr("Main display"), value: "main" }, { text: Tr.tr("Where I am working"), value: "focus" }, { text: Tr.tr("All displays"), value: "all" }],
                get: () => root.service?.get("popups") ?? null, set: value => root.service.set("popups", value)
            }
        ]
    }

    SettingRows {
        visible: root.screen !== null || root.warms
        title: Tr.tr("Brightness & color")
        table: [
            {
                icon: "brightness_6", text: Tr.tr("Brightness"),
                shown: () => root.dims, low: 0, high: 1,
                get: () => root.screen ? root.brightness?.levelFor(root.screen.name) ?? 0 : 0, set: value => root.brightness.setLevel(root.screen.name, value)
            },
            {
                icon: "brightness", text: Tr.tr("Change all screens together"), about: Tr.tr("Keys, wheel and slider move them by the same step"),
                shown: () => root.brightness?.canTogether,
                get: () => root.brightness?.together, set: on => root.brightness.setTogether(on)
            },
            {
                icon: "info", text: () => root.screen ? root.brightness?.wayText(root.screen.name) ?? "" : "",
                shown: () => root.dims && Boolean(root.brightness?.wayText(root.screen.name)), value: ""
            },
            {
                icon: "brightness", text: Tr.tr("Change brightness automatically when lighting changes"), about: Tr.tr("Move the brightness and it follows from there"),
                shown: () => root.dims && Boolean(root.roomLight?.isHere(root.screen.name)),
                get: () => root.roomLight?.on, set: on => root.roomLight.setOn(on)
            },
            {
                icon: "night_light", text: Tr.tr("Night light"), about: Tr.tr("Use warmer colors to help block blue light"),
                shown: () => root.warms,
                get: () => root.nightLight?.on, set: on => root.nightLight.setOn(on)
            },
            {
                icon: "dark_mode", text: Tr.tr("Strength of the night light"),
                shown: () => root.warms, low: 0, high: 1,
                get: () => (root.nightLight?.strength ?? 50) / 100, set: value => root.nightLight.setStrength(Math.round(value * 100))
            },
            {
                icon: "schedule", text: Tr.tr("Night light by itself"), about: () => root.nightLight?.sunText ?? "",
                shown: () => root.warms, choices: () => root.nightLight?.kinds ?? [], get: () => root.nightLight?.kind ?? null,
                set: value => root.nightLight.setKind(value)
            },
            {
                text: Tr.tr("From"),
                shown: () => root.warms && root.nightLight.kind === "hours", choices: () => root.nightLight?.fromChoices ?? [],
                get: () => root.nightLight?.from ?? null, set: value => root.nightLight.setHours(value, root.nightLight.to)
            },
            {
                text: Tr.tr("To"),
                shown: () => root.warms && root.nightLight.kind === "hours", choices: () => root.nightLight?.toChoices ?? [],
                get: () => root.nightLight?.to ?? null, set: value => root.nightLight.setHours(root.nightLight.from, value)
            },
            {
                icon: "games", text: Tr.tr("Smooth in games"), about: () => root.service?.smoothText(root.screen) ?? "",
                shown: () => Boolean(root.screen?.can.vrr), off: () => !(Boolean(root.service?.maySmooth(root.screen))), choices: () => root.service?.smoothWays ?? [],
                get: () => root.service?.smooth(root.screen) ?? null, set: value => root.service.setSmooth(root.screen, value)
            },
            {
                icon: "brightness", text: Tr.tr("HDR"), about: () => root.service?.hdrText(root.screen) ?? "",
                shown: () => Boolean(root.screen?.can.hdr), off: () => !(Boolean(root.service?.mayHdr(root.screen))), choices: () => root.service?.hdrWays ?? [],
                get: () => root.service?.hdr(root.screen) ?? null, set: value => root.service.setHdr(root.screen, value)
            },
            {
                icon: "brightness_6", text: Tr.tr("Brightness of what is not HDR"),
                shown: () => Boolean(root.screen?.can.hdr) && root.service?.hdr(root.screen) === "always", off: () => !root.service?.mayHdr(root.screen), low: 0, high: 1,
                get: () => root.service?.sdrLevel(root.screen) ?? 0, set: value => root.service.setSdrLevel(root.screen, value)
            },
            {
                icon: "palette", text: Tr.tr("Color profile"), about: () => root.service?.profileText(root.screen),
                shown: () => root.screen !== null,
                actions: () => [...(root.service?.profileName(root.screen) ? [{ text: Tr.tr("Remove"), off: !root.service.mayProfile(root.screen), run: () => root.service.dropProfile(root.screen) }] : []), { text: Tr.tr("Browse"), off: !root.service?.mayProfile(root.screen), run: () => root.service.pickProfile(root.screen) }]
            }
        ]
    }

    SectionHeader {
        visible: SettingsKit.hasComponent("DesktopWays")
        text: Tr.tr("Desktops")
    }

    DesktopWays {
        visible: SettingsKit.hasComponent("DesktopWays")
        value: root.multitasking?.get("desktops") ?? "separate"
        onPicked: value => root.multitasking.set("desktops", value)
    }
}
