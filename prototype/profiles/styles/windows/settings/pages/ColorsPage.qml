// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var service: root.services?.accent ?? null
    readonly property string accent: String(root.service?.value ?? "#0078d4").toLowerCase()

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
                Row {
                    spacing: 8

                    Label {
                        page: root
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.tr("Custom color")
                    }
                    TextBox {
                        id: hex

                        readonly property bool valid: /^#[0-9a-f]{6}$/i.test(hex.text)

                        page: root
                        width: 110
                        text: root.accent
                        wrong: !hex.valid
                        onAccepted: {
                            if (hex.valid)
                                root.service.pick(hex.text);
                        }
                    }
                    PushButton {
                        page: root
                        text: root.tr("Apply")
                        enabled: hex.valid && hex.text.toLowerCase() !== root.accent
                        onClicked: hex.accepted()
                    }
                    PushButton {
                        page: root
                        text: root.tr("Reset")
                        enabled: Boolean(root.service?.changed)
                        onClicked: root.service.reset()
                    }
                }
            }
        }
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
}
