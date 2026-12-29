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
    readonly property var shown: root.hw?.together ? root.hw.lights.filter(l => l.usable).slice(0, 1) : (root.hw?.lights ?? [])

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
            value: ""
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

                SectionHeader {
                    first: part.index === 0
                    text: root.hw?.together ? Tr.tr("All lights") : Tr.tr(part.light?.name ?? "")
                }

                NoteText {
                    text: part.light?.why ?? ""
                }

                ConnectedRect {
                    first: true
                    Layout.fillWidth: true
                    implicitHeight: picture.implicitHeight + Tokens.padding.large * 2

                    LightPicture {
                        id: picture

                        anchors.fill: parent
                        anchors.margins: Tokens.padding.large
                        hardware: root.hw
                        light: part.light
                        radius: Tokens.rounding.medium
                        off: Colours.palette.surfaceContainerHighest
                        line: Colours.palette.outlineVariant
                        ink: Colours.palette.onSurface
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
                    onMoved: value => {
                        const steps = Math.min(100, part.light.steps);
                        const level = Math.round(Math.max(1, Math.round(value * steps)) * 100 / steps);
                        if (level !== part.look.level)
                            part.set({ level, on: true });
                    }
                }

                ChoiceRow {
                    visible: (part.light?.effects.length ?? 0) > 0
                    label: Tr.tr("Ready looks")
                    fallbackText: Tr.tr("Choose")
                    choices: root.hw && part.light ? root.hw.presetsFor(part.light.id).map(p => ({ text: p.name, value: p })) : []
                    onPicked: value => root.hw.usePreset(part.light.id, value)
                }

                ChoiceRow {
                    visible: (part.light?.effects.length ?? 0) > 0
                    label: Tr.tr("Effect")
                    fallbackText: Tr.tr("Choose")
                    choices: (part.light?.effects ?? []).map(e => ({ text: Tr.tr(e.name), value: e.id }))
                    value: part.look.effect
                    onPicked: value => root.hw.chooseEffect(part.light.id, value)
                }

                Repeater {
                    model: (part.effect?.settings ?? []).filter(s => s.choices.length > 0)

                    ChoiceRow {
                        required property var modelData

                        label: Tr.tr(modelData.name)
                        choices: modelData.choices.map(c => ({ text: Tr.tr(c.name), value: c.value }))
                        value: root.hw.settingOf(part.light.id, modelData)
                        onPicked: value => root.hw.setSetting(part.light.id, modelData.id, value)
                    }
                }

                Repeater {
                    model: (part.effect?.settings ?? []).filter(s => s.choices.length === 0)

                    SliderRow {
                        id: amount

                        required property var modelData

                        icon: "tune"
                        label: Tr.tr(amount.modelData.name)
                        value: (root.hw.settingOf(part.light.id, amount.modelData) - amount.modelData.min) / (amount.modelData.max - amount.modelData.min)
                        valueLabel: `${Math.round(value * 100)}%`
                        onMoved: value => root.hw.setSetting(part.light.id, amount.modelData.id, Math.round((amount.modelData.min + value * (amount.modelData.max - amount.modelData.min)) * 100) / 100)
                    }
                }

                ChoiceRow {
                    visible: (part.effect?.colors ?? 0) > 0
                    label: Tr.tr("Colours from")
                    choices: [{ text: Tr.tr("Own"), value: "own" }, { text: Tr.tr("Accent colour"), value: "accent" }, ...(part.light?.draws ? [{ text: Tr.tr("Colours of the style"), value: "palette" }] : [])]
                    value: part.look.accent ? "accent" : part.look.palette ? "palette" : "own"
                    onPicked: value => root.hw.setSource(part.light.id, value)
                }

                ColourRow {
                    visible: part.ownColours
                    label: part.zone >= 0 && part.byZone ? Tr.tr(part.zones[part.zone].name) : Tr.tr("Colour")
                    subtext: part.byZone ? Tr.tr("Click a part of the picture to give it its own") : ""
                    current: part.color
                    onPicked: color => part.setColor(color)
                }

                ConnectedRect {
                    visible: part.ownColours
                    Layout.fillWidth: true
                    implicitHeight: 140 + Tokens.padding.large * 2

                    LightField {
                        anchors.fill: parent
                        anchors.margins: Tokens.padding.large
                        radius: Tokens.rounding.small
                        line: Colours.palette.outlineVariant
                        value: part.color
                        onPicked: color => part.setColor(color)
                    }
                }

                ColourRow {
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
                    choices: [{ text: Tr.tr("Slow"), value: "low" }, { text: Tr.tr("Medium"), value: "med" }, { text: Tr.tr("Fast"), value: "high" }]
                    value: part.look.speed
                    onPicked: value => part.set({ speed: value })
                }

                InfoRow {
                    last: true
                    label: Tr.tr("Works through")
                    subtext: part.light?.tried || part.light?.driver === "generic" ? "" : Tr.tr("Not tried on a real one yet")
                    value: part.light?.through ?? ""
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

        SectionHeader {
            visible: root.shown.length > 0
            text: Tr.tr("Profiles")
        }

        Repeater {
            model: root.hw?.profiles ?? []

            RowButton {
                id: profile

                required property var modelData
                required property int index

                first: profile.index === 0
                icon: root.hw.profile === profile.modelData.name ? "radio_button_checked" : "radio_button_unchecked"
                text: profile.modelData.name
                onClicked: root.hw.useProfile(profile.modelData.name)
            }
        }

        RowButton {
            visible: (root.hw?.profile ?? "") !== ""
            icon: "delete"
            text: Tr.tr("Delete the profile %1").arg(root.hw?.profile ?? "")
            onClicked: root.hw.dropProfile(root.hw.profile)
        }

        TextFieldRow {
            id: naming

            visible: root.shown.length > 0
            first: (root.hw?.profiles.length ?? 0) === 0
            last: true
            label: Tr.tr("Save what shows now")
            subtext: Tr.tr("Give it a name and press Enter")
            placeholderText: Tr.tr("Name")
            maximumLength: 40
            onEditingFinished: value => {
                if (value.trim() === "")
                    return;
                root.hw.saveProfile(value);
                naming.clear();
            }
        }

        SectionHeader {
            visible: root.hw?.canDraw ?? false
            text: Tr.tr("Reacting")
        }

        Repeater {
            model: root.hw?.canDraw ? [
                { key: "keys", title: Tr.tr("Typed keys glow"), sub: root.hw?.keysWhy || Tr.tr("Only where a key was pressed, never which one; nothing is kept") },
                { key: "heat", title: Tr.tr("Heat of the processor as a bar"), sub: "" },
                { key: "volume", title: Tr.tr("Volume as a bar while it changes"), sub: "" },
                { key: "brightness", title: Tr.tr("Screen brightness as a bar while it changes"), sub: "" },
                { key: "jobs", title: Tr.tr("A colour when a job ends"), sub: Tr.tr("In a terminal: make; muda device job $?") }
            ] : []

            ToggleRow {
                required property var modelData
                required property int index

                first: index === 0
                last: index === 4
                text: modelData.title
                subtext: modelData.sub
                checked: root.hw.react[modelData.key]
                onToggled: root.hw.setReact(modelData.key, checked)
            }
        }

        SectionHeader {
            visible: root.shown.length > 0
            text: Tr.tr("When")
        }

        ToggleRow {
            visible: (root.hw?.lights.length ?? 0) > 1
            first: true
            text: Tr.tr("All lights together")
            subtext: Tr.tr("One choice for every device")
            checked: root.hw?.together ?? false
            onToggled: root.hw.setOption("together", checked)
        }

        ChoiceRow {
            visible: root.shown.length > 0
            first: (root.hw?.lights.length ?? 0) < 2
            label: Tr.tr("Off when nobody is there")
            choices: [0, 1, 2, 5, 10, 30].map(n => ({ text: n === 0 ? Tr.tr("Never") : n === 1 ? Tr.tr("After 1 minute") : Tr.tr("After %1 minutes").arg(n), value: n }))
            value: root.hw?.darkAfter ?? 0
            onPicked: value => root.hw.setOption("darkAfter", value)
        }

        ToggleRow {
            visible: root.shown.length > 0 && Boolean(root.hw?.machine.battery)
            text: Tr.tr("Off on battery")
            checked: root.hw?.darkOnBattery ?? false
            onToggled: root.hw.setOption("darkOnBattery", checked)
        }

        ToggleRow {
            visible: root.shown.length > 0 && root.hw?.machine.kind === "laptop"
            text: Tr.tr("Off with the lid closed")
            checked: root.hw?.darkLid ?? false
            onToggled: root.hw.setOption("darkLid", checked)
        }

        ToggleRow {
            visible: root.shown.length > 0
            text: Tr.tr("Off while the screen is locked")
            checked: root.hw?.darkLocked ?? false
            onToggled: root.hw.setOption("darkLocked", checked)
        }

        ToggleRow {
            visible: root.shown.length > 0
            last: true
            text: Tr.tr("Own lights for each style")
            subtext: Tr.tr("They change with the style of the desktop")
            checked: root.hw?.perStyle ?? false
            onToggled: root.hw.setOption("perStyle", checked)
        }
    }

    component ColourRow: InfoRow {
        id: colour

        signal picked(color: string)

        property string current: ""

        value: ""
        implicitHeight: 60

        LightSwatches {
            anchors.right: parent.right
            anchors.rightMargin: Tokens.padding.largeIncreased
            anchors.verticalCenter: parent.verticalCenter
            colors: root.hw?.palette ?? []
            value: colour.current
            ink: Colours.palette.onSurface
            line: Colours.palette.outlineVariant
            field: Colours.palette.surfaceContainerHighest
            fieldRadius: Tokens.rounding.small
            font: Tokens.font.label.small
            onPicked: color => colour.picked(color)
        }
    }
}
