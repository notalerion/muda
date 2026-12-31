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
    readonly property var brightness: SettingsKit.services?.brightness ?? null
    readonly property var system: SettingsKit.services?.system ?? null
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
                subtext: Tr.tr("Reverting to previous display settings in %1 seconds.").arg(root.service?.left ?? 0)
                actions: [{ text: Tr.tr("Revert"), run: () => root.service.revert() }, { text: Tr.tr("Keep changes"), run: () => root.service.keep() }]
            }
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
                label: root.screen ? root.screen.model || root.screen.name : Tr.tr("No display found")
                value: root.screen?.model ? root.screen.name : ""
                actions: root.screen ? [{ text: Tr.tr("Identify"), run: () => root.service.identify() }] : []
            }
        }

        Group {
            title: Tr.tr("Scale & layout")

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
        }

        Group {
            visible: root.screens.length > 1
            title: Tr.tr("Multiple displays")

            ToggleRow {
                enabled: !checked
                text: Tr.tr("Make this my main display")
                subtext: Tr.tr("Programs without a place of their own open here")
                checked: root.screen !== null && root.screen.name === root.main
                onToggled: root.service.setMain(root.screen.name)
            }

            ToggleRow {
                text: Tr.tr("Open programs on the display where they were closed")
                checked: Boolean(root.service?.get("remember"))
                onToggled: root.service.set("remember", checked)
            }

            ToggleRow {
                text: Tr.tr("Hold dragged windows at the edge between displays")
                checked: Boolean(root.service?.get("hold"))
                onToggled: root.service.set("hold", checked)
            }

            ChoiceRow {
                label: Tr.tr("Show notifications and volume on")
                choices: [{ text: Tr.tr("Main display"), value: "main" }, { text: Tr.tr("Where I am working"), value: "focus" }, { text: Tr.tr("All displays"), value: "all" }]
                value: root.service?.get("popups") ?? null
                onPicked: value => root.service.set("popups", value)
            }
        }

        Group {
            visible: light.visible || night.visible
            title: Tr.tr("Brightness & color")

            SliderRow {
                id: light

                visible: root.screen !== null && Boolean(root.brightness?.canSet(root.screen.name))
                icon: "brightness_6"
                label: Tr.tr("Brightness")
                value: root.screen ? root.brightness?.levelFor(root.screen.name) ?? 0 : 0
                valueLabel: `${Math.round(value * 100)} %`
                onMoved: value => root.brightness.setLevel(root.screen.name, Math.max(0.01, value))
            }

            ToggleRow {
                id: night

                visible: Boolean(root.system?.hasNightLight)
                text: Tr.tr("Night light")
                checked: Boolean(root.system?.nightLight)
                onToggled: root.system.setNightLight(checked)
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
