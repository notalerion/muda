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
PageBase {
    id: root

    readonly property var hw: SettingsKit.services?.hardware ?? null
    // One stands for all when they are set together
    readonly property var shown: root.hw?.lightsShown ?? []

    title: Tr.tr("Lights")
    isSubPage: true

    Component.onCompleted: root.hw?.refresh()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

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
                        width: parent?.width ?? 0
                        implicitHeight: picture.implicitHeight + Tokens.padding.large * 2

                        LightPicture {
                            id: picture

                            anchors.fill: parent
                            anchors.margins: Tokens.padding.large
                            anchors.leftMargin: SettingsKit.active ? 0 : Tokens.padding.large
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

                    ToggleRow {
                        text: Tr.tr("On")
                        subtext: root.hw?.dark ? Tr.tr("Dark now, by the rules below") : ""
                        disabled: !lamp.light?.usable
                        checked: lamp.look.on === true
                        onToggled: lamp.set({ on: checked })
                    }

                    SliderRow {
                        visible: Boolean(lamp.light?.hasLevel)
                        enabled: Boolean(lamp.light?.usable)
                        icon: "brightness_6"
                        label: Tr.tr("Brightness")
                        value: (lamp.look.level ?? 0) / 100
                        valueLabel: `${Math.round(lamp.look.level ?? 0)}%`
                        onMoved: value => root.hw.setLevelPart(lamp.light.id, value)
                    }

                    ChoiceRow {
                        visible: choices.length > 0
                        label: Tr.tr("Ready looks")
                        fallbackText: Tr.tr("Choose")
                        choices: lamp.light ? root.hw.presetChoices(lamp.light.id) : []
                        onPicked: value => root.hw.usePreset(lamp.light.id, value)
                    }

                    ChoiceRow {
                        visible: (lamp.light?.effects.length ?? 0) > 0
                        label: Tr.tr("Effect")
                        fallbackText: Tr.tr("Choose")
                        choices: lamp.light ? root.hw.effectChoices(lamp.light.id) : []
                        value: lamp.look.effect
                        onPicked: value => root.hw.chooseEffect(lamp.light.id, value)
                    }

                    Repeater {
                        model: root.hw?.listSettings(lamp.effect) ?? []

                        ChoiceRow {
                            required property var modelData

                            label: modelData.name
                            choices: modelData.choices
                            value: root.hw.settingOf(lamp.light.id, modelData)
                            onPicked: value => root.hw.setSetting(lamp.light.id, modelData.id, value)
                        }
                    }

                    Repeater {
                        model: root.hw?.rangeSettings(lamp.effect) ?? []

                        SliderRow {
                            id: amount

                            required property var modelData

                            icon: "tune"
                            label: amount.modelData.name
                            value: root.hw.settingPart(lamp.light.id, amount.modelData)
                            valueLabel: `${Math.round(value * 100)}%`
                            onMoved: value => root.hw.setSettingPart(lamp.light.id, amount.modelData, value)
                        }
                    }

                    ChoiceRow {
                        visible: (lamp.effect?.colors ?? 0) > 0
                        label: Tr.tr("Colours from")
                        choices: lamp.light ? root.hw.sourceChoices(lamp.light.id) : []
                        value: lamp.light ? root.hw.sourceOf(lamp.light.id) : null
                        onPicked: value => root.hw.setSource(lamp.light.id, value)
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
                        visible: lamp.ownColours
                        width: parent?.width ?? 0
                        implicitHeight: 140 + Tokens.padding.large * 2

                        LightField {
                            anchors.fill: parent
                            anchors.margins: Tokens.padding.large
                            anchors.leftMargin: SettingsKit.active ? 0 : Tokens.padding.large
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

                    RowButton {
                        visible: lamp.blends
                        icon: "gradient"
                        text: Tr.tr("Blend from the left colour to the right one")
                        onClicked: lamp.blend()
                    }

                    ChoiceRow {
                        visible: Boolean(lamp.effect?.speed)
                        label: Tr.tr("Speed")
                        choices: root.hw?.speeds ?? []
                        value: lamp.look.speed
                        onPicked: value => lamp.set({ speed: value })
                    }

                    InfoRow {
                        label: Tr.tr("Works through")
                        subtext: lamp.light?.tried || lamp.light?.driver === "generic" ? "" : Tr.tr("Not tried on a real one yet")
                        value: lamp.light?.through ?? ""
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

        Group {
            visible: root.shown.length > 0
            title: Tr.tr("Profiles")

            Repeater {
                model: root.hw?.profiles ?? []

                InfoRow {
                    id: profile

                    required property var modelData
                    readonly property bool current: root.hw.profile === profile.modelData.name

                    label: profile.modelData.name
                    value: profile.current ? Tr.tr("On now") : ""
                    actions: [
                        { text: Tr.tr("Use"), off: profile.current, run: () => root.hw.useProfile(profile.modelData.name) },
                        { text: Tr.tr("Delete"), bad: true, run: () => root.hw.dropProfile(profile.modelData.name) }
                    ]
                }
            }

            TextFieldRow {
                id: naming

                label: Tr.tr("Save what shows now")
                subtext: Tr.tr("Give it a name and press Enter")
                placeholderText: Tr.tr("Name")
                maximumLength: 40
                onAccepted: name => {
                    if (name.trim() === "")
                        return;
                    root.hw.saveProfile(name);
                    naming.clear();
                }
            }
        }

        Group {
            visible: root.hw?.canDraw ?? false
            title: Tr.tr("Reacting")

            Repeater {
                model: root.hw?.reactions ?? []

                ToggleRow {
                    required property var modelData

                    text: modelData.title
                    subtext: modelData.sub
                    checked: root.hw.react[modelData.key]
                    onToggled: root.hw.setReact(modelData.key, checked)
                }
            }
        }

        Group {
            visible: root.shown.length > 0
            title: Tr.tr("When")

            ToggleRow {
                visible: (root.hw?.lights.length ?? 0) > 1
                text: Tr.tr("All lights together")
                subtext: Tr.tr("One choice for every device")
                checked: root.hw?.together ?? false
                onToggled: root.hw.setOption("together", checked)
            }

            ChoiceRow {
                label: Tr.tr("Off when nobody is there")
                choices: root.hw?.darkTimes ?? []
                value: root.hw?.darkAfter ?? 0
                onPicked: value => root.hw.setOption("darkAfter", value)
            }

            ToggleRow {
                visible: Boolean(root.hw?.machine.battery)
                text: Tr.tr("Off on battery")
                checked: root.hw?.darkOnBattery ?? false
                onToggled: root.hw.setOption("darkOnBattery", checked)
            }

            ToggleRow {
                visible: root.hw?.machine.kind === "laptop"
                text: Tr.tr("Off with the lid closed")
                checked: root.hw?.darkLid ?? false
                onToggled: root.hw.setOption("darkLid", checked)
            }

            ToggleRow {
                text: Tr.tr("Off while the screen is locked")
                checked: root.hw?.darkLocked ?? false
                onToggled: root.hw.setOption("darkLocked", checked)
            }

            ToggleRow {
                text: Tr.tr("Own lights for each style")
                subtext: Tr.tr("They change with the style of the desktop")
                checked: root.hw?.perStyle ?? false
                onToggled: root.hw.setOption("perStyle", checked)
            }
        }
    }

    component ColourRow: InfoRow {
        id: colour

        signal picked(color: string)

        property string current: ""
        property var colors: []

        implicitHeight: 64

        LightSwatches {
            anchors.right: parent.right
            anchors.rightMargin: Tokens.padding.largeIncreased
            anchors.verticalCenter: parent.verticalCenter
            colors: colour.colors
            value: colour.current
            ink: SettingsKit.colorValue("fg", Colours.palette.onSurface)
            line: SettingsKit.colorValue("cardBorderColor", Colours.palette.outlineVariant)
            field: SettingsKit.colorValue("inputBg", Colours.palette.surfaceContainerHighest)
            fieldRadius: Tokens.rounding.small
            font: SettingsKit.active ? Qt.font({ family: SettingsKit.kit.monoFont, pixelSize: 11 }) : Tokens.font.label.small
            onPicked: color => colour.picked(color)
        }
    }
}
