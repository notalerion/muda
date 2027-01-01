// SPDX-License-Identifier: GPL-3.0-or-later
// From: pages/DisplayPage.qml of the style nothing, now with the rows every style draws
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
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
    property string chosen: ""
    // Screens as they were dragged, not applied yet
    property var draft: null
    readonly property var shown: root.draft ?? root.service?.sized ?? []

    onScreensChanged: root.draft = null

    function drop(name: string, x: real, y: real): void {
        root.draft = root.service.moved(root.shown, name, x, y);
    }

    title: Tr.tr("Display")

    Connections {
        target: root.service

        function onAskingChanged(): void {
            if (root.service.asking)
                root.flickable.contentY = -root.flickable.topMargin;
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            visible: Boolean(root.service?.asking)
            first: true

            InfoRow {
                icon: "help"
                label: Tr.tr("Keep these display settings?")
                subtext: Tr.trN("Reverting to previous display settings in %n second.", "Reverting to previous display settings in %n seconds.", root.service?.left ?? 0)
                actions: [{ text: Tr.tr("Revert"), run: () => root.service.revert() }, { text: Tr.tr("Keep changes"), run: () => root.service.keep() }]
            }
        }

        NoteText {
            text: root.screens.length > 1 ? Tr.tr("Select a display to change its settings. Drag displays to arrange them.") : ""
        }

        ScreenMap {
            visible: root.screens.length > 0
            page: root
        }

        Group {
            first: true

            InfoRow {
                visible: root.draft !== null
                icon: "dashboard"
                label: Tr.tr("New arrangement")
                actions: [{ text: Tr.tr("Cancel"), run: () => root.draft = null }, { text: Tr.tr("Apply"), run: () => root.service.place(root.draft) }]
            }

            InfoRow {
                icon: "monitor"
                label: root.screen ? (root.screens.length > 1 ? `${root.screens.indexOf(root.screen) + 1}: ` : "") + (root.screen.model || root.screen.name) : Tr.tr("No display found")
                value: root.screen?.model ? root.screen.name : ""
                actions: root.screen ? [{ text: Tr.tr("Identify"), run: () => root.service.identify() }] : []
            }
        }

        Group {
            title: Tr.tr("Scale & layout")

            NoteText {
                text: root.service && !root.service.free ? Tr.tr("Extend the displays (Super + P) to change these") : ""
            }

            Repeater {
                model: [
                    { what: "scale", text: Tr.tr("Scale"), sub: Tr.tr("Change the size of text, apps, and other items") },
                    { what: "resolution", text: Tr.tr("Display resolution"), sub: Tr.tr("Adjust the resolution to fit your connected display") },
                    { what: "rate", text: Tr.tr("Refresh rate"), sub: Tr.tr("A higher rate gives smoother motion") },
                    { what: "orientation", text: Tr.tr("Display orientation"), sub: "" }
                ]

                ChoiceRow {
                    id: way

                    required property var modelData

                    enabled: root.free
                    label: way.modelData.text
                    subtext: way.modelData.sub
                    choices: !root.screen ? [] : way.modelData.what === "scale" ? root.service.scales(root.screen) : way.modelData.what === "resolution" ? root.service.resolutions(root.screen) : way.modelData.what === "rate" ? root.service.rates(root.screen) : root.service.turns
                    value: root.screen ? root.service.current(root.screen, way.modelData.what) : null
                    onPicked: value => root.service.pick(root.screen, way.modelData.what, value, root.main)
                }
            }

            ChoiceRow {
                visible: Boolean(root.service?.scaledX11)
                icon: "apps"
                label: Tr.tr("Older programs")
                subtext: Tr.tr("Choose Enlarged if one is too small. Holds after the program is opened again")
                choices: root.service?.x11Ways ?? []
                value: root.service?.get("sharpX11") ?? null
                onPicked: value => root.service.set("sharpX11", value)
            }

            ToggleRow {
                visible: Boolean(root.rotation?.there) && root.screen?.name === root.rotation.panel
                icon.name: "monitor"
                text: Tr.tr("Keep the screen as it is")
                subtext: Tr.tr("It does not turn with the computer")
                checked: Boolean(root.rotation?.held)
                onToggled: root.rotation.setHeld(checked)
            }
        }

        Group {
            visible: root.screens.length > 1
            title: Tr.tr("Multiple displays")

            ToggleRow {
                enabled: !checked
                icon.name: "monitor"
                text: Tr.tr("Make this my main display")
                subtext: Tr.tr("Programs without a place of their own open here")
                checked: root.screen !== null && root.screen.name === root.main
                onToggled: root.service.setMain(root.screen.name)
            }

            ToggleRow {
                icon.name: "open"
                text: Tr.tr("Open programs on the display where they were closed")
                checked: Boolean(root.service?.get("remember"))
                onToggled: root.service.set("remember", checked)
            }

            ToggleRow {
                icon.name: "monitor"
                text: Tr.tr("Hold dragged windows at the edge between displays")
                checked: Boolean(root.service?.get("hold"))
                onToggled: root.service.set("hold", checked)
            }

            ToggleRow {
                icon.name: "mouse"
                text: Tr.tr("Ease pointer movement between displays")
                subtext: Tr.tr("It goes on where the edges of two displays do not meet")
                checked: Boolean(root.service?.get("crossEdges"))
                onToggled: root.service.set("crossEdges", checked)
            }

            ChoiceRow {
                icon: "notifications"
                label: Tr.tr("Show notifications and volume on")
                choices: [{ text: Tr.tr("Main display"), value: "main" }, { text: Tr.tr("Where I am working"), value: "focus" }, { text: Tr.tr("All displays"), value: "all" }]
                value: root.service?.get("popups") ?? null
                onPicked: value => root.service.set("popups", value)
            }
        }

        Group {
            visible: root.screen !== null || night.visible
            title: Tr.tr("Brightness & color")

            SliderRow {
                id: light

                visible: root.screen !== null && Boolean(root.brightness?.canSet(root.screen.name))
                icon: "brightness_6"
                label: Tr.tr("Brightness")
                value: root.screen ? root.brightness?.levelFor(root.screen.name) ?? 0 : 0
                valueLabel: `${Math.round(value * 100)} %`
                onMoved: value => root.brightness.setLevel(root.screen.name, value)
            }

            ToggleRow {
                visible: Boolean(root.brightness?.canTogether)
                icon.name: "brightness"
                text: Tr.tr("Change all screens together")
                subtext: Tr.tr("Keys, wheel and slider move them by the same step")
                checked: Boolean(root.brightness?.together)
                onToggled: root.brightness.setTogether(checked)
            }

            InfoRow {
                visible: light.visible && label !== ""
                icon: "info"
                label: root.screen ? root.brightness?.wayText(root.screen.name) ?? "" : ""
            }

            ToggleRow {
                visible: light.visible && Boolean(root.roomLight?.isHere(root.screen.name))
                icon.name: "brightness"
                text: Tr.tr("Change brightness automatically when lighting changes")
                subtext: Tr.tr("Move the brightness and it follows from there")
                checked: Boolean(root.roomLight?.on)
                onToggled: root.roomLight.setOn(checked)
            }

            ToggleRow {
                id: night

                visible: Boolean(root.nightLight?.there)
                icon.name: "night_light"
                text: Tr.tr("Night light")
                subtext: Tr.tr("Use warmer colors to help block blue light")
                checked: Boolean(root.nightLight?.on)
                onToggled: root.nightLight.setOn(checked)
            }

            SliderRow {
                visible: night.visible
                icon: "dark_mode"
                label: Tr.tr("Strength of the night light")
                value: (root.nightLight?.strength ?? 50) / 100
                valueLabel: `${Math.round(value * 100)} %`
                onMoved: value => root.nightLight.setStrength(Math.round(value * 100))
            }

            ChoiceRow {
                visible: night.visible
                icon: "schedule"
                label: Tr.tr("Night light by itself")
                subtext: root.nightLight?.sunText ?? ""
                choices: root.nightLight?.kinds ?? []
                value: root.nightLight?.kind ?? null
                onPicked: value => root.nightLight.setKind(value)
            }

            ChoiceRow {
                visible: night.visible && root.nightLight.kind === "hours"
                label: Tr.tr("From")
                choices: root.nightLight?.fromChoices ?? []
                value: root.nightLight?.from ?? null
                onPicked: value => root.nightLight.setHours(value, root.nightLight.to)
            }

            ChoiceRow {
                visible: night.visible && root.nightLight.kind === "hours"
                label: Tr.tr("To")
                choices: root.nightLight?.toChoices ?? []
                value: root.nightLight?.to ?? null
                onPicked: value => root.nightLight.setHours(root.nightLight.from, value)
            }

            ChoiceRow {
                visible: Boolean(root.screen?.can.vrr)
                enabled: Boolean(root.service?.maySmooth(root.screen))
                icon: "games"
                label: Tr.tr("Smooth in games")
                subtext: root.service?.smoothText(root.screen) ?? ""
                choices: root.service?.smoothWays ?? []
                value: root.service?.smooth(root.screen) ?? null
                onPicked: value => root.service.setSmooth(root.screen, value)
            }

            ChoiceRow {
                visible: Boolean(root.screen?.can.hdr)
                enabled: Boolean(root.service?.mayHdr(root.screen))
                icon: "brightness"
                label: Tr.tr("HDR")
                subtext: root.service?.hdrText(root.screen) ?? ""
                choices: root.service?.hdrWays ?? []
                value: root.service?.hdr(root.screen) ?? null
                onPicked: value => root.service.setHdr(root.screen, value)
            }

            SliderRow {
                visible: Boolean(root.screen?.can.hdr) && root.service?.hdr(root.screen) === "always"
                enabled: Boolean(root.service?.mayHdr(root.screen))
                icon: "brightness_6"
                label: Tr.tr("Brightness of what is not HDR")
                value: root.service?.sdrLevel(root.screen) ?? 0
                valueLabel: `${Math.round(value * 100)} %`
                onMoved: value => root.service.setSdrLevel(root.screen, value)
            }

            InfoRow {
                visible: root.screen !== null
                icon: "palette"
                label: Tr.tr("Color profile")
                subtext: root.service?.profileText(root.screen) ?? ""
                actions: [...(root.service?.profileName(root.screen) ? [{ text: Tr.tr("Remove"), off: !root.service.mayProfile(root.screen), run: () => root.service.dropProfile(root.screen) }] : []), { text: Tr.tr("Browse"), off: !root.service?.mayProfile(root.screen), run: () => root.service.pickProfile(root.screen) }]
            }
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
}
