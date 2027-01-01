// SPDX-License-Identifier: GPL-3.0-or-later
// From: settings/pages/TextPage.qml of the style nothing
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.modules.nexus
import qs.modules.nexus.common
import qs.pieces

PageBase {
    id: root

    readonly property var access: SettingsKit.services?.access ?? null
    readonly property var filter: root.access?.colourFilter ?? null
    readonly property var pointerKeys: root.access?.pointerKeys ?? null
    readonly property var flash: root.access?.noticeFlash ?? null
    readonly property bool flashes: (root.flash?.how ?? "off") !== "off"
    readonly property var fonts: root.access?.fonts ?? ({})
    readonly property real factor: root.access?.textScale ?? 1
    readonly property var families: Qt.fontFamilies().map(f => ({ text: f, value: f }))
    readonly property var sizes: [8, 9, 10, 11, 12, 13, 14, 16, 18, 20].map(n => ({ text: String(n), value: n }))
    readonly property var scales: [1, 1.1, 1.25, 1.5, 1.75, 2, 2.25].map(v => ({ text: `${Math.round(v * 100)}%`, value: v }))

    readonly property bool cards: Boolean(SettingsKit.kit?.foldingGroups)

    component Head: SectionHeader {
        visible: root.cards
    }

    component Inset: Item {
        id: inset

        default property alias body: room.data

        implicitHeight: room.childrenRect.height + room.y * 2
        height: implicitHeight

        RowPlace {
            row: inset
        }

        Item {
            id: room

            x: root.cards ? 58 : 0
            y: root.cards ? 12 : 0
            width: inset.width - x - (root.cards ? 16 : 0)
        }
    }

    title: Tr.tr("Text and pointer")
    isSubPage: true
    Component.onCompleted: root.access?.load()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Head {
            first: true
            text: Tr.tr("Vision")
        }

        Group {
            first: true
            title: root.cards ? "" : Tr.tr("Text size")

            ConnectedRect {
                useKitChrome: true
                width: parent?.width ?? 0
                implicitHeight: sample.implicitHeight + Tokens.padding.large * 2

                FontSample {
                    id: sample

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: SettingsKit.kit?.bareCards ? 0 : Tokens.padding.largeIncreased
                    anchors.rightMargin: anchors.leftMargin
                    family: root.fonts.font || SettingsKit.kit?.fontFamily || Tokens.font.body.small.family
                    font.pointSize: (root.fonts.font_size || 10) * root.factor
                    wrapMode: Text.Wrap
                    text: Tr.tr("The quick brown fox jumps over the lazy dog")
                }
            }

            ChoiceRow {
                icon: "text_size"
                label: Tr.tr("Text size")
                subtext: Tr.tr("Muda itself grows up to 150%; Files and other programs of KDE and Qt show it when they are opened again")
                fallbackText: `${Math.round(root.factor * 100)}%`
                choices: root.scales
                value: root.factor
                onPicked: value => root.access.setTextScale(value)
            }
        }

        Group {
            visible: Boolean(root.access?.fonts)
            title: Tr.tr("Fonts of programs")
            icon: "rename"
            about: root.cards ? Tr.tr("The letters in menus, buttons and lists; a program shows them when it is opened again") : ""
            value: `${root.fonts.font ?? ""} ${root.fonts.font_size ?? ""}`

            NoteText {
                text: root.cards ? "" : Tr.tr("The letters in menus, buttons and lists; a program shows them when it is opened again")
            }

            PickRow {
                page: root
                icon: "text_fields"
                label: Tr.tr("Text")
                choices: root.families
                value: root.fonts.font
                fallbackText: root.fonts.font ?? ""
                onPicked: value => root.access.setFonts({ font: value })
            }

            ChoiceRow {
                label: Tr.tr("Size")
                fallbackText: String(root.fonts.font_size ?? "")
                choices: root.sizes
                value: root.fonts.font_size
                onPicked: value => root.access.setFonts({ font_size: value })
            }

            PickRow {
                page: root
                icon: "terminal"
                label: Tr.tr("Code and terminals")
                choices: root.families
                value: root.fonts.mono_font
                fallbackText: root.fonts.mono_font ?? ""
                onPicked: value => root.access.setFonts({ mono_font: value })
            }

            ChoiceRow {
                label: Tr.tr("Size")
                fallbackText: String(root.fonts.mono_font_size ?? "")
                choices: root.sizes
                value: root.fonts.mono_font_size
                onPicked: value => root.access.setFonts({ mono_font_size: value })
            }

            RowButton {
                disabled: Object.keys(root.access?.ownFonts ?? {}).length === 0
                icon: "undo"
                text: Tr.tr("As the style has them")
                onClicked: root.access.setFonts(null)
            }
        }

        Group {
            visible: root.cards
            first: true

            ToggleRow {
                icon.name: "transparency"
                text: Tr.tr("Transparency effects")
                subtext: Tr.tr("Make panels see-through")
                checked: SettingsData.transparency
                onToggled: SettingsData.setTransparency(checked)
            }

            ToggleRow {
                icon.name: "animation"
                text: Tr.tr("Animation effects")
                subtext: Tr.tr("Movement of windows")
                checked: SettingsData.animations
                onToggled: SettingsData.setAnimations(checked)
            }

            ChoiceRow {
                visible: SettingsData.animations
                icon: "animation"
                label: Tr.tr("Animation speed")
                subtext: Tr.tr("Panels, menus and windows")
                choices: [{ text: Tr.tr("Calm"), value: 1.5 }, { text: Tr.tr("Normal"), value: 1 }, { text: Tr.tr("Quick"), value: 0.7 }]
                value: SettingsData.motionSpeed
                onPicked: value => SettingsData.setMotionSpeed(value)
            }
        }

        Group {
            visible: root.filter !== null
            title: Tr.tr("Colour filters")
            icon: "palette"
            about: Tr.tr("For eyes that confuse colours, on the whole screen and the lock screen")
            value: root.filter?.on ? root.filter.words[root.filter.kind] : Tr.tr("Off")

            ToggleRow {
                first: true
                last: !strength.visible
                icon.name: "palette"
                text: Tr.tr("Colour filters")
                subtext: root.cards ? "" : Tr.tr("For eyes that confuse colours, on the whole screen and the lock screen")
                checked: Boolean(root.filter?.on)
                onToggled: root.filter.setOn(checked)
            }

            SliderRow {
                id: strength

                visible: Boolean(root.filter?.chosen?.strong)
                last: true
                icon: "tune"
                label: Tr.tr("Strength")
                valueLabel: `${root.filter?.strength ?? 100}%`
                value: ((root.filter?.strength ?? 100) - 10) / 90
                onMoved: value => root.filter.setStrength(10 + value * 90)
            }

            Inset {
                FilterTiles {
                    width: parent.width
                    filter: root.filter
                    radius: SettingsKit.numberValue("cardRadius", Tokens.rounding.large)
                    fg: SettingsKit.colorValue("fg", Colours.palette.onSurface)
                    line: SettingsKit.colorValue("cardBorderColor", Colours.palette.outlineVariant)
                    accent: SettingsKit.colorValue("accent", Colours.palette.primary)
                    tile: SettingsKit.active ? "transparent" : Colours.tPalette.surfaceContainer
                    face: SettingsKit.kit?.fontFamily ?? Tokens.font.body.small.family
                }
            }

            NoteText {
                text: Tr.tr("Screenshots and recordings keep the true colours. Only what gpu-screen-recorder records, such as the last 30 seconds, shows the filter")
            }
        }

        Group {
            first: root.cards
            title: root.cards ? "" : Tr.tr("Contrast")

            ToggleRow {
                first: true
                last: true
                icon.name: "themes"
                text: Tr.tr("High contrast")
                subtext: Tr.tr("Black, white and clear lines, nothing see-through, and a thick frame round what has the keys. Programs follow where they can, some only when opened again")
                checked: Boolean(root.access?.highContrast.on)
                onToggled: root.access.highContrast.setOn(checked)
            }
        }

        Group {
            first: root.cards
            title: root.cards ? "" : Tr.tr("Mouse pointer")

            PointerRow {
                visible: !root.cards
            }

            NavRow {
                visible: root.cards
                icon: "pointer"
                text: Tr.tr("Mouse pointer")
                subtext: Tr.tr("Shape, colour and size")
                onClicked: root.nState.go(SettingsKit.pageIndex("mouse"))
            }

            ToggleRow {
                first: true
                last: true
                icon.name: "mouse"
                text: Tr.tr("Show the pointer with Ctrl")
                subtext: Tr.tr("Press Ctrl alone and let go: rings close around the pointer. Not while a window fills the screen")
                checked: Boolean(root.access?.findPointer.on)
                onToggled: root.access.findPointer.setOn(checked)
            }
        }

        Group {
            visible: root.cards
            first: true

            ToggleRow {
                icon.name: "search"
                text: Tr.tr("Magnifier")
                subtext: Tr.tr("Win + plus and Win + minus change it, Win + Esc turns it off")
                checked: (SettingsKit.services?.magnifier?.zoom ?? 1) > 1
                onToggled: SettingsKit.services.magnifier.step(checked ? 1 : 0)
            }
        }

        Head {
            text: Tr.tr("Hearing")
        }

        Group {
            visible: root.flash !== null
            first: root.cards
            title: root.cards ? "" : Tr.tr("Notifications you can see")

            ChoiceRow {
                icon: "notifications"
                label: Tr.tr("Flash the screen when a notification comes")
                subtext: Tr.tr("One soft flash, also on the lock screen and over a film. Not with do not disturb, or while the screen is shared or recorded")
                choices: [
                    { text: Tr.tr("Off"), value: "off" },
                    { text: Tr.tr("The edge"), value: "edge" },
                    { text: Tr.tr("The whole screen"), value: "whole" }
                ]
                value: root.flash?.how
                onPicked: value => root.flash.setHow(value)
            }

            ColourRow {
                visible: root.flashes
                label: Tr.tr("Colour")
                colors: root.flash?.colours ?? []
                current: root.flash?.colour ?? ""
                onPicked: color => root.flash.setColour(color)
            }

            RowButton {
                visible: root.flashes
                icon: "lightbulb"
                text: Tr.tr("Show it")
                onClicked: root.flash.show()
            }
        }

        NavRow {
            visible: root.cards
            first: true
            last: true
            icon: "volume_up"
            text: Tr.tr("Audio")
            subtext: Tr.tr("Volume, output device")
            onClicked: root.nState.go(SettingsKit.pageIndex("sound"))
        }

        Head {
            text: Tr.tr("Interaction")
        }

        Group {
            visible: root.pointerKeys !== null
            title: Tr.tr("Mouse keys")
            icon: "pointer"
            about: Tr.tr("Move the pointer with the number pad")
            value: root.pointerKeys?.on ? Tr.tr("On") : Tr.tr("Off")

            ToggleRow {
                first: true
                icon.name: "mouse"
                text: Tr.tr("Move the pointer with the number pad")
                subtext: root.pointerKeys?.on ? root.pointerKeys.sentence : Tr.tr("%1 turns it on and off too").arg(root.pointerKeys?.shortcut ?? "")
                checked: Boolean(root.pointerKeys?.on)
                onToggled: root.pointerKeys.setOn(checked)
            }

            ToggleRow {
                last: true
                icon.name: "keyboard"
                text: Tr.tr("Letters instead of the number pad")
                subtext: Tr.tr("For a keyboard without one. Named as on a US keyboard")
                checked: Boolean(root.pointerKeys?.letters)
                onToggled: root.pointerKeys.setLetters(checked)
            }

            Inset {
                PointerKeyMap {
                    width: parent.width
                    pointerKeys: root.pointerKeys
                    radius: SettingsKit.numberValue("cardRadius", Tokens.rounding.large)
                    fg: SettingsKit.colorValue("fg", Colours.palette.onSurface)
                    line: SettingsKit.colorValue("cardBorderColor", Colours.palette.outlineVariant)
                    tile: SettingsKit.active ? "transparent" : Colours.tPalette.surfaceContainer
                    face: SettingsKit.kit?.fontFamily ?? Tokens.font.body.small.family
                }
            }

            NoteText {
                text: Tr.tr("Hold Ctrl to go faster, Shift to go slower")
            }
        }

        Group {
            first: root.cards
            title: root.cards ? "" : Tr.tr("On-screen keyboard")

            ToggleRow {
                first: true
                last: true
                icon.name: "keyboard"
                text: Tr.tr("On-screen keyboard")
                subtext: root.access?.screenKeys.partMissing ? Tr.tr("A part of it is missing here; it comes with the next update of the desktop") : Tr.tr("Type with the mouse or a finger, also on the lock screen. Its sign is in the bar, Win + Ctrl + O shows and hides it")
                checked: Boolean(root.access?.screenKeys.on)
                onToggled: root.access.screenKeys.setOn(checked)
            }
        }

        Group {
            visible: root.cards
            first: true

            RowButton {
                icon: "keyboard"
                text: Tr.tr("Keyboard shortcuts")
                subtext: Tr.tr("See all of them and change them: Win + Shift + /")
                plainEnd: true
                onClicked: SettingsKit.services.shortcuts.show()
            }

            NavRow {
                icon: "keyboard"
                text: Tr.tr("A key for a program")
                subtext: Tr.tr("One press starts it")
                onClicked: root.nState.go(SettingsKit.pageIndex("program-keys"))
            }
        }
    }
}
