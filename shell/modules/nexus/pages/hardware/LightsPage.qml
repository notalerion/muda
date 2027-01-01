// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common
import qs.pieces
import qs.profiles.services

// Every light of the computer: how bright, which effect and colour, and when it goes dark
RowsPage {
    id: root

    readonly property var hw: SettingsKit.services?.hardware ?? null
    // One stands for all when they are set together
    readonly property var shown: root.hw?.lightsShown ?? []

    title: Tr.tr("Lights")

    Component.onCompleted: root.hw?.refresh()

    NoteText {
        text: root.hw?.error ?? ""
        bad: true
    }

    InfoRow {
        visible: root.shown.length === 0
        first: true
        last: true
        icon: "lightbulb"
        label: Tr.tr("No light was found that can be set")
        subtext: Tr.tr("Mice, memory and strips are shown when the server of OpenRGB runs")
    }

    Repeater {
        model: root.shown.length

        ColumnLayout {
            id: part

            required property int index
            readonly property var presets: lamp.light ? root.hw.presetChoices(lamp.light.id) : []

            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall / 2

            LampChoice {
                id: lamp

                hardware: root.hw
                index: part.index
            }

            NoteText {
                text: lamp.light?.why ?? ""
            }

            Group {
                first: part.index === 0
                title: root.hw?.together ? Tr.tr("All lights") : Tr.tr(lamp.light?.name ?? "")

                ConnectedRect {
                    useKitChrome: !SettingsKit.kit?.bareCards
                    width: parent?.width ?? 0
                    implicitHeight: picture.implicitHeight + Tokens.padding.large * 2

                    LightPicture {
                        id: picture

                        anchors.fill: parent
                        anchors.margins: Tokens.padding.large
                        anchors.leftMargin: SettingsKit.kit?.bareCards ? 0 : Tokens.padding.large
                        anchors.rightMargin: anchors.leftMargin
                        hardware: root.hw
                        light: lamp.light
                        radius: Tokens.rounding.medium
                        off: SettingsKit.colorValue("navActive", Colours.palette.surfaceContainerHighest)
                        line: SettingsKit.colorValue("cardBorderColor", Colours.palette.outlineVariant)
                        ink: SettingsKit.colorValue("fg", Colours.palette.onSurface)
                        pick: lamp.byZone
                        chosen: lamp.zone
                        onPicked: index => lamp.zone = index
                    }
                }

                RowTable {
                    table: [
                        {
                            text: Tr.tr("On"), about: () => root.hw?.dark ? Tr.tr("Dark now, by the rules below") : "",
                            off: () => !lamp.light?.usable,
                            get: () => lamp.look.on === true, set: on => lamp.set({ on })
                        },
                        {
                            icon: "brightness_6", text: Tr.tr("Brightness"),
                            shown: () => lamp.light?.hasLevel, off: () => !lamp.light?.usable, low: 0, high: 1,
                            get: () => (lamp.look.level ?? 0) / 100, set: value => root.hw.setLevelPart(lamp.light.id, value)
                        },
                        {
                            icon: "lightbulb", text: Tr.tr("Ready looks"),
                            shown: () => part.presets.length > 0, choices: () => part.presets, otherwise: Tr.tr("Choose"),
                            get: () => null, set: value => root.hw.usePreset(lamp.light.id, value)
                        },
                        {
                            icon: "lightbulb", text: Tr.tr("Effect"),
                            shown: () => (lamp.light?.effects.length ?? 0) > 0, choices: () => lamp.light ? root.hw.effectChoices(lamp.light.id) : [],
                            otherwise: Tr.tr("Choose"),
                            get: () => lamp.look.effect, set: value => root.hw.chooseEffect(lamp.light.id, value)
                        },
                        {
                            each: () => root.hw?.listSettings(lamp.effect),
                            row: one => ({
                                text: one.name,
                                choices: one.choices,
                                get: () => root.hw.settingOf(lamp.light.id, one), set: value => root.hw.setSetting(lamp.light.id, one.id, value)
                            })
                        },
                        {
                            each: () => root.hw?.rangeSettings(lamp.effect),
                            row: amount => ({
                                icon: "tune", text: amount.name,
                                low: 0, high: 1,
                                get: () => root.hw.settingPart(lamp.light.id, amount), set: value => root.hw.setSettingPart(lamp.light.id, amount, value)
                            })
                        },
                        {
                            icon: "palette", text: Tr.tr("Colours from"),
                            shown: () => (lamp.effect?.colors ?? 0) > 0, choices: () => lamp.light ? root.hw.sourceChoices(lamp.light.id) : [],
                            get: () => lamp.light ? root.hw.sourceOf(lamp.light.id) : null, set: value => root.hw.setSource(lamp.light.id, value)
                        }
                    ]
                }

                ColourRow {
                    colors: root.hw?.palette ?? []
                    visible: lamp.ownColours
                    label: lamp.picked ? Tr.tr(lamp.picked.name) : Tr.tr("Colour")
                    subtext: lamp.byZone ? Tr.tr("Click a part of the picture to give it its own") : ""
                    current: lamp.color
                    onPicked: color => lamp.setColor(color)
                }

                ConnectedRect {
                    useKitChrome: !SettingsKit.kit?.bareCards
                    visible: lamp.ownColours
                    width: parent?.width ?? 0
                    implicitHeight: 140 + Tokens.padding.large * 2

                    LightField {
                        anchors.fill: parent
                        anchors.margins: Tokens.padding.large
                        anchors.leftMargin: SettingsKit.kit?.bareCards ? 0 : Tokens.padding.large
                        anchors.rightMargin: anchors.leftMargin
                        radius: Tokens.rounding.small
                        line: SettingsKit.colorValue("cardBorderColor", Colours.palette.outlineVariant)
                        value: lamp.color
                        onPicked: color => lamp.setColor(color)
                    }
                }

                ColourRow {
                    colors: root.hw?.palette ?? []
                    visible: (lamp.effect?.colors ?? 0) > 1 && !lamp.look.palette
                    label: Tr.tr("Second colour")
                    current: lamp.look.color2
                    onPicked: color => lamp.set({ color2: color, on: true })
                }

                RowTable {
                    table: [
                        { icon: "gradient", text: Tr.tr("Blend from the left colour to the right one"), shown: () => lamp.blends, run: () => lamp.blend() },
                        {
                            icon: "speed", text: Tr.tr("Speed"),
                            shown: () => Boolean(lamp.effect?.speed), choices: () => root.hw?.speeds ?? [], get: () => lamp.look.speed,
                            set: value => lamp.set({ speed: value })
                        },
                        {
                            text: Tr.tr("Works through"), about: () => lamp.light?.tried || lamp.light?.driver === "generic" ? "" : Tr.tr("Not tried on a real one yet"),
                            value: () => lamp.light?.through ?? ""
                        }
                    ]
                }
            }
        }
    }

    RowButton {
        visible: root.shown.length === 0
        first: true
        last: true
        icon: "add"
        text: Tr.tr("Add my device")
        disabled: root.hw?.asking ?? true
        onClicked: root.hw.addDevice()
    }

    NoteText {
        text: root.shown.length === 0 ? root.hw?.answer?.text ?? "" : ""
    }

    SettingRows {
        visible: root.shown.length > 0
        title: Tr.tr("Profiles")
        table: [
            {
                each: () => root.hw?.profiles,
                row: profile => {
                    const current = root.hw.profile === profile.name;
                    return {
                        text: profile.name,
                        value: current ? Tr.tr("On now") : "",
                        actions: [
                            { text: Tr.tr("Use"), off: current, run: () => root.hw.useProfile(profile.name) },
                            { text: Tr.tr("Delete"), bad: true, run: () => root.hw.dropProfile(profile.name) }
                        ]
                    };
                }
            },
            {
                text: Tr.tr("Save what shows now"), about: Tr.tr("Give it a name and press Enter"),
                hint: Tr.tr("Name"), most: 40,
                take: name => {
                    if (name.trim() === "")
                        return;
                    root.hw.saveProfile(name);
                }
            }
        ]
    }

    SettingRows {
        visible: root.hw?.canDraw ?? false
        title: Tr.tr("Reacting")
        table: [
            {
                each: () => root.hw?.reactions,
                row: one => ({ text: one.title, about: one.sub, get: () => root.hw.react[one.key], set: on => root.hw.setReact(one.key, on) })
            }
        ]
    }

    SettingRows {
        visible: root.shown.length > 0
        title: Tr.tr("When")
        table: [
            {
                icon: "lightbulb", text: Tr.tr("All lights together"), about: Tr.tr("One choice for every device"),
                shown: () => (root.hw?.lights.length ?? 0) > 1, get: () => root.hw?.together ?? false, set: on => root.hw.setOption("together", on)
            },
            {
                icon: "schedule", text: Tr.tr("Off when nobody is there"),
                choices: () => root.hw?.darkTimes ?? [], get: () => root.hw?.darkAfter ?? 0, set: value => root.hw.setOption("darkAfter", value)
            },
            {
                icon: "battery", text: Tr.tr("Off on battery"),
                shown: () => Boolean(root.hw?.machine.battery), get: () => root.hw?.darkOnBattery ?? false, set: on => root.hw.setOption("darkOnBattery", on)
            },
            {
                icon: "laptop", text: Tr.tr("Off with the lid closed"),
                shown: () => root.hw?.machine.kind === "laptop", get: () => root.hw?.darkLid ?? false, set: on => root.hw.setOption("darkLid", on)
            },
            { icon: "lock", text: Tr.tr("Off while the screen is locked"), get: () => root.hw?.darkLocked ?? false, set: on => root.hw.setOption("darkLocked", on) },
            {
                icon: "palette", text: Tr.tr("Own lights for each style"), about: Tr.tr("They change with the style of the desktop"),
                get: () => root.hw?.perStyle ?? false, set: on => root.hw.setOption("perStyle", on)
            }
        ]
    }
}
