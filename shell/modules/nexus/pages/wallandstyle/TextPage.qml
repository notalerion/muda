// SPDX-License-Identifier: GPL-3.0-or-later
// From: settings/pages/TextPage.qml of the style nothing
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.modules.nexus
import qs.modules.nexus.common
import qs.pieces

RowsPage {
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
    Component.onCompleted: root.access?.load()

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

        RowTable {
            table: [
                {
                    icon: "text_size", text: Tr.tr("Text size"), about: Tr.tr("Muda itself grows up to 150%; Files and other programs of KDE and Qt show it when they are opened again"),
                    choices: root.scales, otherwise: () => `${Math.round(root.factor * 100)}%`, get: () => root.factor, set: value => root.access.setTextScale(value)
                }
            ]
        }
    }

    SettingRows {
        visible: Boolean(root.access?.fonts)
        title: Tr.tr("Fonts of programs")
        icon: "rename"
        about: root.cards ? Tr.tr("The letters in menus, buttons and lists; a program shows them when it is opened again") : ""
        value: `${root.fonts.font ?? ""} ${root.fonts.font_size ?? ""}`
        page: root
        values: root.fonts
        keep: (key, value) => root.access.setFonts({ [key]: value })
        table: [
            { note: () => root.cards ? "" : Tr.tr("The letters in menus, buttons and lists; a program shows them when it is opened again") },
            { key: "font", icon: "text_fields", text: Tr.tr("Text"), choices: root.families, long: true, otherwise: () => root.fonts.font ?? "" },
            { key: "font_size", text: Tr.tr("Size"), choices: root.sizes, otherwise: () => String(root.fonts.font_size ?? "") },
            { key: "mono_font", icon: "terminal", text: Tr.tr("Code and terminals"), choices: root.families, long: true, otherwise: () => root.fonts.mono_font ?? "" },
            { key: "mono_font_size", text: Tr.tr("Size"), choices: root.sizes, otherwise: () => String(root.fonts.mono_font_size ?? "") },
            { icon: "undo", text: Tr.tr("As the style has them"), off: () => Object.keys(root.access?.ownFonts ?? {}).length === 0, run: () => root.access.setFonts(null) }
        ]
    }

    SettingRows {
        visible: root.cards
        first: true
        table: [
            {
                icon: "transparency", text: Tr.tr("Transparency effects"), about: Tr.tr("Make panels see-through"),
                get: () => SettingsData.transparency, set: on => SettingsData.setTransparency(on)
            },
            { icon: "animation", text: Tr.tr("Animation effects"), about: Tr.tr("Movement of windows"), get: () => SettingsData.animations, set: on => SettingsData.setAnimations(on) },
            {
                icon: "animation", text: Tr.tr("Animation speed"), about: Tr.tr("Panels, menus and windows"),
                shown: () => SettingsData.animations,
                choices: [{ text: Tr.tr("Calm"), value: 1.5 }, { text: Tr.tr("Normal"), value: 1 }, { text: Tr.tr("Quick"), value: 0.7 }],
                get: () => SettingsData.motionSpeed, set: value => SettingsData.setMotionSpeed(value)
            }
        ]
    }

    Group {
        visible: root.filter !== null
        title: Tr.tr("Colour filters")
        icon: "palette"
        about: Tr.tr("For eyes that confuse colours, on the whole screen and the lock screen")
        value: root.filter?.on ? root.filter.words[root.filter.kind] : Tr.tr("Off")

        RowTable {
            table: [
                {
                    icon: "palette", text: Tr.tr("Colour filters"), about: () => root.cards ? "" : Tr.tr("For eyes that confuse colours, on the whole screen and the lock screen"),
                    get: () => root.filter?.on, set: on => root.filter.setOn(on)
                },
                {
                    icon: "tune", text: Tr.tr("Strength"), low: 10, high: 100, words: value => `${value}%`, shown: () => root.filter?.chosen?.strong,
                    get: () => root.filter?.strength ?? 100, set: value => root.filter.setStrength(value)
                }
            ]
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

    SettingRows {
        first: root.cards
        title: root.cards ? "" : Tr.tr("Contrast")
        table: [
            {
                icon: "themes", text: Tr.tr("High contrast"),
                about: Tr.tr("Black, white and clear lines, nothing see-through, and a thick frame round what has the keys. Programs follow where they can, some only when opened again"),
                get: () => root.access?.highContrast.on, set: on => root.access.highContrast.setOn(on)
            }
        ]
    }

    Group {
        first: root.cards
        title: root.cards ? "" : Tr.tr("Mouse pointer")

        PointerRow {
            visible: !root.cards
        }

        RowTable {
            table: [
                { icon: "pointer", text: Tr.tr("Mouse pointer"), about: Tr.tr("Shape, colour and size"), shown: () => root.cards, open: () => root.nState.go(SettingsKit.pageIndex("mouse")) },
                {
                    icon: "mouse", text: Tr.tr("Show the pointer with Ctrl"),
                    about: Tr.tr("Press Ctrl alone and let go: rings close around the pointer. Not while a window fills the screen"),
                    get: () => root.access?.findPointer.on, set: on => root.access.findPointer.setOn(on)
                }
            ]
        }
    }

    SettingRows {
        visible: root.cards
        first: true
        table: [
            {
                icon: "search", text: Tr.tr("Magnifier"), about: Tr.tr("Win + plus and Win + minus change it, Win + Esc turns it off"),
                get: () => (SettingsKit.services?.magnifier?.zoom ?? 1) > 1, set: on => SettingsKit.services.magnifier.step(on ? 1 : 0)
            }
        ]
    }

    Head {
        text: Tr.tr("Hearing")
    }

    Group {
        visible: root.flash !== null
        first: root.cards
        title: root.cards ? "" : Tr.tr("Notifications you can see")

        RowTable {
            table: [
                {
                    icon: "notifications", text: Tr.tr("Flash the screen when a notification comes"),
                    about: Tr.tr("One soft flash, also on the lock screen and over a film. Not with do not disturb, or while the screen is shared or recorded"),
                    choices: [{ text: Tr.tr("Off"), value: "off" }, { text: Tr.tr("The edge"), value: "edge" }, { text: Tr.tr("The whole screen"), value: "whole" }],
                    get: () => root.flash?.how, set: value => root.flash.setHow(value)
                }
            ]
        }

        ColourRow {
            visible: root.flashes
            label: Tr.tr("Colour")
            colors: root.flash?.colours ?? []
            current: root.flash?.colour ?? ""
            onPicked: color => root.flash.setColour(color)
        }

        RowTable {
            table: [{ icon: "lightbulb", text: Tr.tr("Show it"), shown: () => root.flashes, run: () => root.flash.show() }]
        }
    }

    SettingRows {
        visible: root.cards
        first: true
        table: [{ icon: "volume_up", text: Tr.tr("Audio"), about: Tr.tr("Volume, output device"), open: () => root.nState.go(SettingsKit.pageIndex("sound")) }]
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

        RowTable {
            table: [
                {
                    icon: "mouse", text: Tr.tr("Move the pointer with the number pad"),
                    about: () => root.pointerKeys?.on ? root.pointerKeys.sentence : Tr.tr("%1 turns it on and off too").arg(root.pointerKeys?.shortcut ?? ""),
                    get: () => root.pointerKeys?.on, set: on => root.pointerKeys.setOn(on)
                },
                {
                    icon: "keyboard", text: Tr.tr("Letters instead of the number pad"), about: Tr.tr("For a keyboard without one. Named as on a US keyboard"),
                    get: () => root.pointerKeys?.letters, set: on => root.pointerKeys.setLetters(on)
                }
            ]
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

    SettingRows {
        first: root.cards
        title: root.cards ? "" : Tr.tr("On-screen keyboard")
        table: [
            {
                icon: "keyboard", text: Tr.tr("On-screen keyboard"),
                about: () => root.access?.screenKeys.partMissing ? Tr.tr("A part of it is missing here; it comes with the next update of the desktop") : Tr.tr("Type with the mouse or a finger, also on the lock screen. Its sign is in the bar, Win + Ctrl + O shows and hides it"),
                get: () => root.access?.screenKeys.on, set: on => root.access.screenKeys.setOn(on)
            }
        ]
    }

    SettingRows {
        visible: root.cards
        first: true
        table: [
            {
                icon: "keyboard", text: Tr.tr("Keyboard shortcuts"), about: Tr.tr("See all of them and change them: Win + Shift + /"), plain: true,
                run: () => SettingsKit.services.shortcuts.show()
            },
            { icon: "keyboard", text: Tr.tr("A key for a program"), about: Tr.tr("One press starts it"), open: () => root.nState.go(SettingsKit.pageIndex("program-keys")) }
        ]
    }
}
