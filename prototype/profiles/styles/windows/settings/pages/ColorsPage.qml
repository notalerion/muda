// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var service: root.services?.accent ?? null
    readonly property string accent: String(root.service?.value ?? "#0078d4").toLowerCase()

    // Accent and tint together
    readonly property var sets: [
        { name: root.tr("Red"), accent: "#e81123", tint: 45 },
        { name: root.tr("Forest"), accent: "#10893e", tint: 35 },
        { name: root.tr("Ocean"), accent: "#0063b1", tint: 45 },
        { name: root.tr("Violet"), accent: "#744da9", tint: 40 },
        { name: root.tr("Sunset"), accent: "#ca5010", tint: 40 },
        { name: root.tr("Graphite"), accent: "#68768a", tint: 30 }
    ]
    // Three lighter and three darker, as Windows makes them of an accent
    readonly property var shades: [0.6, 0.4, 0.2, 0, -0.2, -0.4, -0.6].map(step => {
        const c = Qt.color(root.accent);
        const to = step > 0 ? 1 : 0;
        const k = Math.abs(step);
        return Qt.rgba(c.r + (to - c.r) * k, c.g + (to - c.g) * k, c.b + (to - c.b) * k, 1).toString().toLowerCase();
    })

    // The slider shows each step at once and writes when it rests
    property int wanted: 0
    Timer {
        id: settle

        interval: 500
        onTriggered: root.service.setTint(root.wanted)
    }
    AccentDialog {
        id: custom

        page: root
        onPicked: colour => root.service.pick(colour)
    }

    component Swatch: Rectangle {
        id: swatch

        required property string modelData
        readonly property bool chosen: swatch.modelData === root.accent

        width: 44
        height: 44
        radius: 4
        color: swatch.modelData
        border.width: swatch.chosen || area.containsMouse ? 2 : 0
        border.color: (swatch.chosen ? root.kit?.fg : root.kit?.mutedFg) ?? "#ffffff"

        Rectangle {
            anchors.right: parent.right
            anchors.top: parent.top
            width: 18
            height: 18
            radius: 4
            visible: swatch.chosen
            color: root.kit?.fg ?? "#ffffff"

            Label {
                anchors.centerIn: parent
                page: root
                text: "\u2713"
                font.pixelSize: 12
                color: root.kit?.dark ? "#000000" : "#ffffff"
            }
        }
        MouseArea {
            id: area

            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.service.pick(swatch.modelData)
        }
    }

    ComboRow {
        page: root
        icon: "palette"
        title: root.tr("Choose your mode")
        sub: root.tr("Change the colors that appear in Windows and your apps")
        value: root.kit?.dark ? "dark" : "light"
        choices: [
            {
                text: root.tr("Light"),
                value: "light"
            },
            {
                text: root.tr("Dark"),
                value: "dark"
            }
        ]
        onPicked: v => root.services.profile.setMode(v)
    }
    SwitchRow {
        page: root
        icon: "transparency"
        title: root.tr("Transparency effects")
        sub: root.tr("Windows and surfaces appear translucent")
        on: Boolean(root.sys?.transparency)
        onMoved: v => root.sys.setTransparency(v)
    }
    Expander {
        id: glass

        readonly property var now: root.service?.glass ?? null
        readonly property bool on: glass.now?.blur === true

        page: root
        open: true
        icon: "transparency"
        title: root.tr("Blur instead of gray")
        sub: root.tr("See the desktop, blurred, through Settings, windows and panels")
        value: glass.on ? root.tr("On") : root.tr("Off")

        InnerSwitch {
            page: root
            title: root.tr("Blur behind windows")
            sub: root.sys?.transparency ? "" : root.tr("Needs transparency effects")
            enabled: Boolean(root.sys?.transparency)
            opacity: enabled ? 1 : 0.4
            on: glass.on
            onMoved: on => root.service.setGlass("blur", on)
        }
        InnerSlider {
            page: root
            visible: glass.on
            title: root.tr("See-through")
            to: 90
            unit: " %"
            value: clearing.running ? clearing.wanted : glass.now?.clear ?? 0
            onPicked: value => {
                clearing.wanted = value;
                clearing.restart();
            }

            Timer {
                id: clearing

                property int wanted: 0

                interval: 250
                onTriggered: root.service.setGlass("clear", clearing.wanted)
            }
        }
        InnerCombo {
            page: root
            visible: glass.on
            title: root.tr("Amount of blur")
            choices: [
                { text: root.tr("Light"), value: "light" },
                { text: root.tr("Normal"), value: "normal" },
                { text: root.tr("Strong"), value: "strong" }
            ]
            value: glass.now?.softness
            onPicked: value => root.service.setGlass("softness", value)
        }
        InnerSwitch {
            page: root
            visible: glass.on
            title: root.tr("Start, taskbar menus and panels too")
            on: glass.now?.panels === true
            onMoved: on => root.service.setGlass("panels", on)
        }
        InnerCombo {
            page: root
            visible: glass.on
            title: root.tr("File Explorer and other programs")
            sub: root.tr("Their text and pictures fade a little too")
            choices: [
                { text: root.tr("Not see-through"), value: 0 },
                { text: root.tr("A little"), value: 10 },
                { text: root.tr("Medium"), value: 20 },
                { text: root.tr("A lot"), value: 30 }
            ]
            value: glass.now?.fade
            onPicked: value => root.service.setGlass("fade", value)
        }
    }
    Expander {
        id: shape

        readonly property var now: root.service?.glass ?? null

        page: root
        icon: "monitor"
        title: root.tr("Shape of windows")
        sub: root.tr("Corners, border and shadow")

        InnerCombo {
            page: root
            title: root.tr("Corners")
            choices: [
                { text: root.tr("Round, as in Windows 11"), value: "round" },
                { text: root.tr("Slightly round"), value: "small" },
                { text: root.tr("Square, as in Windows 10"), value: "square" }
            ]
            value: shape.now?.corners
            onPicked: value => root.service.setGlass("corners", value)
        }
        InnerSwitch {
            page: root
            title: root.tr("Thin line around windows")
            on: shape.now?.border !== false
            onMoved: on => root.service.setGlass("border", on)
        }
        InnerSwitch {
            page: root
            title: root.tr("Shadow below windows")
            on: shape.now?.shadow !== false
            onMoved: on => root.service.setGlass("shadow", on)
        }
        InnerRow {
            page: root
            title: root.tr("Blur and shape as in Windows")

            PushButton {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                page: root
                text: root.tr("Reset")
                enabled: Object.keys(root.service?.entry?.glass ?? {}).length > 0
                onClicked: root.service.resetGlass()
            }
        }
    }
    Expander {
        page: root
        open: true
        icon: "themes"
        title: root.tr("Accent color")

        InnerCombo {
            page: root
            title: root.tr("Accent color")
            value: root.service?.automatic ? "automatic" : "manual"
            choices: [
                {
                    text: root.tr("Automatic"),
                    value: "automatic"
                },
                {
                    text: root.tr("Manual"),
                    value: "manual"
                }
            ]
            onPicked: v => root.service.setAutomatic(v === "automatic")
        }
        Item {
            width: root.width
            height: colors.height + 32

            Column {
                id: colors

                x: 58
                y: 14
                spacing: 10

                Label {
                    page: root
                    visible: recent.count > 0
                    text: root.tr("Recent colors")
                }
                Row {
                    visible: recent.count > 0
                    spacing: 2

                    Repeater {
                        id: recent

                        model: root.service?.recent ?? []

                        Swatch {}
                    }
                }
                Label {
                    page: root
                    text: root.tr("Windows colors")
                }
                Grid {
                    columns: Math.max(6, Math.min(8, Math.floor((root.width - 74) / 46)))
                    spacing: 2

                    Repeater {
                        model: root.kit?.accentColors ?? []

                        Swatch {}
                    }
                }
                Label {
                    page: root
                    text: root.tr("Shades of your color")
                }
                Row {
                    spacing: 2

                    Repeater {
                        model: root.shades

                        Swatch {}
                    }
                }
                Row {
                    spacing: 8

                    PushButton {
                        page: root
                        text: root.tr("View colors")
                        onClicked: custom.start(root.accent)
                    }
                    PushButton {
                        page: root
                        text: root.tr("Reset")
                        enabled: Boolean(root.service?.changed) || (root.service?.tint ?? 0) > 0
                        onClicked: root.service.reset()
                    }
                }
            }
        }
        InnerSlider {
            page: root
            visible: Boolean(root.service?.onSurfaces)
            title: root.tr("Tint of windows and panels")
            value: root.service?.tint ?? 0
            unit: "%"
            onPicked: v => {
                root.wanted = v;
                root.service.previewTint(v);
                settle.restart();
            }
        }
        Item {
            width: root.width
            height: sets.height + 28

            Flow {
                id: sets

                x: 58
                y: 14
                width: root.width - 74
                spacing: 8

                Repeater {
                    model: root.sets

                    PushButton {
                        id: set

                        required property var modelData

                        page: root
                        text: set.modelData.name
                        onClicked: root.service.preset(set.modelData.accent, set.modelData.tint)

                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: parent.width - 16
                            height: 3
                            radius: 1.5
                            color: set.modelData.accent
                        }
                    }
                }
            }
        }
    }
    SwitchRow {
        page: root
        title: root.tr("Color windows and panels too")
        sub: root.tr("Off: only buttons, selections and the Start logo take the accent color")
        on: Boolean(root.service?.onSurfaces)
        onMoved: v => root.service.setOnSurfaces(v)
    }
    SwitchRow {
        page: root
        title: root.tr("Show accent color on Start and taskbar")
        sub: root.kit?.dark ? "" : root.tr("This option is available in dark mode")
        enabled: Boolean(root.kit?.dark)
        on: Boolean(root.service?.onBars) && Boolean(root.kit?.dark)
        onMoved: v => root.service.setOnBars(v)
    }
    SwitchRow {
        page: root
        title: root.tr("Show accent color on title bars and window borders")
        on: Boolean(root.service?.onFrames)
        onMoved: v => root.service.setOnFrames(v)
    }
    SwitchRow {
        page: root
        visible: Boolean(root.service?.onSurfaces)
        title: root.tr("Color apps too")
        sub: root.tr("The tint also in apps and the terminal")
        on: Boolean(root.service?.programs)
        onMoved: v => root.service.setPrograms(v)
    }
}
