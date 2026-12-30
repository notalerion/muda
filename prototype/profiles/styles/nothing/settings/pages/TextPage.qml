// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// How large text is, and the letters of programs
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var access: root.services?.access ?? null
    readonly property var fonts: root.access?.fonts ?? ({})
    readonly property real factor: root.access?.textScale ?? 1

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    Component.onCompleted: root.access?.load()

    Group {
        kit: root.kit
        title: root.tr("Text size")

        Text {
            x: 18
            width: parent.width - 36
            topPadding: 14
            bottomPadding: 10
            text: root.tr("The quick brown fox jumps over the lazy dog")
            wrapMode: Text.Wrap
            color: root.kit?.fg ?? "#f2f2f2"
            font.family: root.fonts.font || root.kit?.fontFamily || "Space Grotesk"
            font.pixelSize: Math.round((root.fonts.font_size || 10) * 4 / 3 * root.factor)
        }
        Choice {
            kit: root.kit
            title: root.tr("Text size")
            sub: root.tr("Text in programs made with GTK")
            choices: [1, 1.1, 1.25, 1.5, 1.75, 2, 2.25].map(v => ({ text: `${Math.round(v * 100)}%`, value: v }))
            value: root.access?.textScale
            otherText: `${Math.round(root.factor * 100)}%`
            onPicked: v => root.access.setTextScale(v)
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Mouse pointer")

        Loader {
            x: 14
            width: parent.width - 28
            source: root.access?.pointerPicker ?? ""
            onLoaded: {
                item.access = root.access;
                item.tr = text => root.tr(text);
                item.radius = 14;
                item.fg = Qt.binding(() => root.kit?.fg ?? "#f2f2f2");
                item.sub = Qt.binding(() => root.kit?.subfg ?? "#9a9a9a");
                item.tile = "transparent";
                item.line = Qt.binding(() => root.kit?.cardBorderColor ?? "#262626");
                item.accent = Qt.binding(() => root.kit?.accent ?? "#d71921");
                item.face = Qt.binding(() => root.kit?.fontFamily ?? "");
            }
        }
    }

    Group {
        kit: root.kit
        visible: Boolean(root.access?.fonts)
        title: root.tr("Fonts of programs")

        Words {
            kit: root.kit
            text: root.tr("The letters in menus, buttons and lists; a program shows them when it is opened again")
        }
        Repeater {
            model: [
                { title: root.tr("Text"), key: "font" },
                { title: root.tr("Code and terminals"), key: "mono_font" }
            ]

            Column {
                id: letters

                required property var modelData
                readonly property string size: `${letters.modelData.key}_size`

                width: parent?.width ?? 0
                z: size_.expanded ? 10 : 0

                Finder {
                    kit: root.kit
                    icon: "font"
                    title: letters.modelData.title
                    choices: Qt.fontFamilies().map(f => ({ text: f, value: f }))
                    value: root.fonts[letters.modelData.key] ?? ""
                    otherText: root.fonts[letters.modelData.key] ?? ""
                    onPicked: v => root.access.setFonts({ [letters.modelData.key]: v })
                }
                Choice {
                    id: size_

                    kit: root.kit
                    title: root.tr("Size")
                    choices: [8, 9, 10, 11, 12, 13, 14, 16, 18, 20].map(n => ({ text: String(n), value: n }))
                    value: root.fonts[letters.size]
                    otherText: String(root.fonts[letters.size] ?? "")
                    onPicked: v => root.access.setFonts({ [letters.size]: v })
                }
            }
        }
        Line {
            kit: root.kit
            title: root.tr("As the style has them")
            actions: [{ text: root.tr("Reset"), off: Object.keys(root.access?.ownFonts ?? {}).length === 0, run: () => root.access.setFonts(null) }]
        }
    }
}
