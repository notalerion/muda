// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var access: root.services?.access ?? null

    Component.onCompleted: root.access?.load()

    Heading {
        page: root
        topPadding: 0
        text: root.tr("Vision")
    }
    ComboRow {
        page: root
        icon: "text_size"
        title: root.tr("Text size")
        sub: root.tr("Text in programs made with GTK")
        choices: [1, 1.1, 1.25, 1.5, 1.75, 2, 2.25].map(v => ({ text: `${Math.round(v * 100)}%`, value: v }))
        value: root.access?.textScale
        otherText: `${Math.round((root.access?.textScale ?? 1) * 100)}%`
        onPicked: v => root.access.setTextScale(v)
    }
    Expander {
        page: root
        visible: Boolean(root.access?.fonts)
        icon: "rename"
        title: root.tr("Fonts of programs")
        sub: root.tr("The letters in menus, buttons and lists; a program shows them when it is opened again")
        value: `${root.access?.fonts.font ?? ""} ${root.access?.fonts.font_size ?? ""}`

        Repeater {
            model: [
                { title: root.tr("Text"), key: "font" },
                { title: root.tr("Code and terminals"), key: "mono_font" }
            ]

            InnerRow {
                id: letters

                required property var modelData

                page: root
                title: letters.modelData.title

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    PickBox {
                        page: root
                        width: 190
                        choices: Qt.fontFamilies().map(f => ({ text: f, value: f }))
                        value: root.access?.fonts[letters.modelData.key]
                        otherText: root.access?.fonts[letters.modelData.key] ?? ""
                        onPicked: v => root.access.setFonts({ [letters.modelData.key]: v })
                    }
                    PickBox {
                        page: root
                        width: 70
                        implicitWidth: 70
                        choices: [8, 9, 10, 11, 12, 13, 14, 16, 18, 20].map(n => ({ text: String(n), value: n }))
                        value: root.access?.fonts[`${letters.modelData.key}_size`]
                        otherText: String(root.access?.fonts[`${letters.modelData.key}_size`] ?? "")
                        onPicked: v => root.access.setFonts({ [`${letters.modelData.key}_size`]: v })
                    }
                }
            }
        }
        InnerRow {
            page: root
            title: root.tr("As the style has them")

            PushButton {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                page: root
                enabled: Object.keys(root.access?.ownFonts ?? {}).length > 0
                text: root.tr("Reset")
                onClicked: {
                    if (enabled)
                        root.access.setFonts(null);
                }
            }
        }
    }
    SwitchRow {
        page: root
        icon: "transparency"
        title: root.tr("Transparency effects")
        sub: root.tr("Make panels see-through")
        on: Boolean(root.sys?.transparency)
        onMoved: v => root.sys.setTransparency(v)
    }
    SwitchRow {
        page: root
        icon: "animation"
        title: root.tr("Animation effects")
        sub: root.tr("Movement of windows")
        on: Boolean(root.sys?.animations)
        onMoved: v => root.sys.setAnimations(v)
    }
    ComboRow {
        page: root
        visible: Boolean(root.sys?.animations)
        icon: "animation"
        title: root.tr("Animation speed")
        sub: root.tr("Panels, menus and windows")
        value: root.sys?.motionSpeed ?? 1
        choices: [
            { text: root.tr("Calm"), value: 1.5 },
            { text: root.tr("Normal"), value: 1 },
            { text: root.tr("Quick"), value: 0.7 }
        ]
        onPicked: v => root.sys.setMotionSpeed(v)
    }
    ComboRow {
        page: root
        icon: "pointer"
        title: root.tr("Mouse pointer size")
        choices: [24, 32, 48, 64, 96].map(v => ({ text: `${v}`, value: v }))
        value: root.access?.pointerSize
        otherText: `${root.access?.pointerSize ?? ""}`
        onPicked: v => root.access.setPointer(root.access.pointerTheme, v)
    }
    ComboRow {
        page: root
        icon: "palette"
        title: root.tr("Mouse pointer style")
        sub: root.tr("Colour and shape: the pointer themes that are installed")
        choices: (root.access?.pointerThemes ?? []).map(t => ({ text: t, value: t }))
        value: root.access?.pointerTheme
        otherText: root.access?.pointerTheme ?? ""
        onPicked: v => root.access.setPointer(v, root.access.pointerSize)
    }
    SwitchRow {
        page: root
        icon: "search"
        title: root.tr("Magnifier")
        sub: root.tr("Win + plus and Win + minus change it, Win + Esc turns it off")
        on: (root.services?.magnifier?.zoom ?? 1) > 1
        onMoved: on => root.services.magnifier.step(on ? 1 : 0)
    }

    Heading {
        page: root
        text: root.tr("Hearing")
    }
    LinkRow {
        page: root
        icon: "volume_up"
        title: root.tr("Audio")
        sub: root.tr("Volume, output device")
        onOpened: root.go(1024, -1)
    }

    Heading {
        page: root
        text: root.tr("Interaction")
    }
    LinkRow {
        page: root
        arrow: false
        icon: "keyboard"
        enabled: Boolean(root.access?.keyboard)
        title: root.tr("On-screen keyboard")
        sub: root.access?.keyboard ? root.tr("Win + Ctrl + O shows and hides it") : root.tr("It needs the program wvkbd or squeekboard, which is not installed")
        onOpened: root.access.toggleKeyboard()
    }
    LinkRow {
        page: root
        arrow: false
        icon: "keyboard"
        title: root.tr("Keyboard shortcuts")
        sub: root.tr("See all of them and change them: Win + Shift + /")
        onOpened: root.services.shortcuts.show()
    }
}
