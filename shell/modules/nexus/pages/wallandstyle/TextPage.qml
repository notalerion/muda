// SPDX-License-Identifier: GPL-3.0-or-later
// From: settings/pages/TextPage.qml of the style nothing
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var access: SettingsKit.services?.access ?? null
    readonly property var fonts: root.access?.fonts ?? ({})
    readonly property real factor: root.access?.textScale ?? 1
    readonly property var families: Qt.fontFamilies().map(f => ({ text: f, value: f }))
    readonly property var sizes: [8, 9, 10, 11, 12, 13, 14, 16, 18, 20].map(n => ({ text: String(n), value: n }))
    readonly property var scales: [1, 1.1, 1.25, 1.5, 1.75, 2, 2.25].map(v => ({ text: `${Math.round(v * 100)}%`, value: v }))

    title: Tr.tr("Text and pointer")
    isSubPage: true
    Component.onCompleted: root.access?.load()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true
            title: Tr.tr("Text size")

            ConnectedRect {
                width: parent?.width ?? 0
                implicitHeight: sample.implicitHeight + Tokens.padding.large * 2

                FontSample {
                    id: sample

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: SettingsKit.active ? 0 : Tokens.padding.largeIncreased
                    anchors.rightMargin: anchors.leftMargin
                    family: root.fonts.font || SettingsKit.kit?.fontFamily || Tokens.font.body.small.family
                    font.pointSize: (root.fonts.font_size || 10) * root.factor
                    wrapMode: Text.Wrap
                    text: Tr.tr("The quick brown fox jumps over the lazy dog")
                }
            }

            ChoiceRow {
                label: Tr.tr("Text size")
                subtext: Tr.tr("Text in programs made with GTK")
                fallbackText: `${Math.round(root.factor * 100)}%`
                choices: root.scales
                value: root.factor
                onPicked: value => root.access.setTextScale(value)
            }
        }

        Group {
            title: Tr.tr("Mouse pointer")

            PointerRow {}
        }

        Group {
            visible: Boolean(root.access?.fonts)
            title: Tr.tr("Fonts of programs")

            NoteText {
                text: Tr.tr("The letters in menus, buttons and lists; a program shows them when it is opened again")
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
    }
}
