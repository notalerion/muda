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
                readonly property var light: root.shown[part.index] ?? null
                readonly property var look: part.light ? root.hw.look(part.light.id) : ({})
                readonly property var effect: part.light?.effects.find(e => e.id === part.look.effect) ?? null
                property int zone: -1
                readonly property var zones: part.light?.places ?? []
                readonly property bool ownColours: (part.effect?.colors ?? 0) > 0 && !part.look.accent && !part.look.palette
                readonly property bool byZone: part.zones.length > 1 && part.ownColours && Boolean(part.effect?.zones || part.light?.draws)
                readonly property string color: part.zone >= 0 && part.byZone ? part.colorOf(part.zone) : part.look.color ?? "#ffffff"

                function colorOf(index: int): string {
                    return part.look.zones?.[part.zones[index]?.id] ?? part.look.color ?? "#ffffff";
                }

                function setColor(color: string): void {
                    if (part.zone >= 0 && part.byZone)
                        root.hw.setZone(part.light.id, part.zones[part.zone].id, color);
                    else
                        part.set({ color, zones: ({}), on: true });
                }

                function set(what: var): void {
                    root.hw.setLook(part.light.id, what);
                }

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall / 2

                NoteText {
                    text: part.light?.why ?? ""
                }

                Group {
                    first: part.index === 0
                    title: root.hw?.together ? Tr.tr("All lights") : Tr.tr(part.light?.name ?? "")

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
                            light: part.light
                            radius: Tokens.rounding.medium
                            off: SettingsKit.colorValue("navActive", Colours.palette.surfaceContainerHighest)
                            line: SettingsKit.colorValue("cardBorderColor", Colours.palette.outlineVariant)
                            ink: SettingsKit.colorValue("fg", Colours.palette.onSurface)
                            pick: part.byZone
                            chosen: part.zone
                            onPicked: index => part.zone = index
                        }
                    }

                    ToggleRow {
                        text: Tr.tr("On")
                        subtext: root.hw?.dark ? Tr.tr("Dark now, by the rules below") : ""
                        disabled: !part.light?.usable
                        checked: part.look.on === true
                        onToggled: part.set({ on: checked })
                    }

                    SliderRow {
                        visible: Boolean(part.light?.hasLevel)
                        enabled: Boolean(part.light?.usable)
                        icon: "brightness_6"
                        label: Tr.tr("Brightness")
                        value: (part.look.level ?? 0) / 100
                        valueLabel: `${Math.round(part.look.level ?? 0)}%`
                        onMoved: value => root.hw.setLevelPart(part.light.id, value)
                    }

                    ChoiceRow {
                        visible: choices.length > 0
                        label: Tr.tr("Ready looks")
                        fallbackText: Tr.tr("Choose")
                        choices: part.light ? root.hw.presetChoices(part.light.id) : []
                        onPicked: value => root.hw.usePreset(part.light.id, value)
                    }

                    ChoiceRow {
                        visible: (part.light?.effects.length ?? 0) > 0
                        label: Tr.tr("Effect")
                        fallbackText: Tr.tr("Choose")
                        choices: part.light ? root.hw.effectChoices(part.light.id) : []
                        value: part.look.effect
                        onPicked: value => root.hw.chooseEffect(part.light.id, value)
                    }

                    Repeater {
                        model: root.hw?.listSettings(part.effect) ?? []

                        ChoiceRow {
                            required property var modelData

                            label: modelData.name
                            choices: modelData.choices
                            value: root.hw.settingOf(part.light.id, modelData)
                            onPicked: value => root.hw.setSetting(part.light.id, modelData.id, value)
                        }
                    }

                    Repeater {
                        model: root.hw?.rangeSettings(part.effect) ?? []

                        SliderRow {
                            id: amount

                            required property var modelData

                            icon: "tune"
                            label: amount.modelData.name
                            value: root.hw.settingPart(part.light.id, amount.modelData)
                            valueLabel: `${Math.round(value * 100)}%`
                            onMoved: value => root.hw.setSettingPart(part.light.id, amount.modelData, value)
                        }
                    }

                    ChoiceRow {
                        visible: (part.effect?.colors ?? 0) > 0
                        label: Tr.tr("Colours from")
                        choices: part.light ? root.hw.sourceChoices(part.light.id) : []
                        value: part.light ? root.hw.sourceOf(part.light.id) : null
                        onPicked: value => root.hw.setSource(part.light.id, value)
                    }

                    ColourRow {
                        colors: root.hw?.palette ?? []
                        visible: part.ownColours
                        label: part.zone >= 0 && part.byZone ? Tr.tr(part.zones[part.zone].name) : Tr.tr("Colour")
                        subtext: part.byZone ? Tr.tr("Click a part of the picture to give it its own") : ""
                        current: part.color
                        onPicked: color => part.setColor(color)
                    }

                    ConnectedRect {
                        visible: part.ownColours
                        width: parent?.width ?? 0
                        implicitHeight: 140 + Tokens.padding.large * 2

                        LightField {
                            anchors.fill: parent
                            anchors.margins: Tokens.padding.large
                            anchors.leftMargin: SettingsKit.active ? 0 : Tokens.padding.large
                            anchors.rightMargin: anchors.leftMargin
                            radius: Tokens.rounding.small
                            line: SettingsKit.colorValue("cardBorderColor", Colours.palette.outlineVariant)
                            value: part.color
                            onPicked: color => part.setColor(color)
                        }
                    }

                    ColourRow {
                        colors: root.hw?.palette ?? []
                        visible: (part.effect?.colors ?? 0) > 1 && !part.look.palette
                        label: Tr.tr("Second colour")
                        current: part.look.color2
                        onPicked: color => part.set({ color2: color, on: true })
                    }

                    RowButton {
                        visible: part.byZone && part.look.effect === "static"
                        icon: "gradient"
                        text: Tr.tr("Blend from the left colour to the right one")
                        onClicked: root.hw.setGradient(part.light.id, part.colorOf(0), part.colorOf(part.zones.length - 1))
                    }

                    ChoiceRow {
                        visible: Boolean(part.effect?.speed)
                        label: Tr.tr("Speed")
                        choices: root.hw?.speeds ?? []
                        value: part.look.speed
                        onPicked: value => part.set({ speed: value })
                    }

                    InfoRow {
                        label: Tr.tr("Works through")
                        subtext: part.light?.tried || part.light?.driver === "generic" ? "" : Tr.tr("Not tried on a real one yet")
                        value: part.light?.through ?? ""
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
