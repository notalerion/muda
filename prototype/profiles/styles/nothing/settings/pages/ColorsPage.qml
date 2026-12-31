// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../.."
import "../schemes.js" as Schemes

Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var service: root.services?.accent ?? null
    readonly property string accent: String(root.service?.value ?? "").toLowerCase()
    readonly property var colors: root.kit.accentColors ?? []

    spacing: 18

    // The slider shows each step at once and writes when it rests
    property int wanted: 0
    Timer {
        id: settle

        interval: 500
        onTriggered: root.service.setTint(root.wanted)
    }

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function wear(scheme: var): void {
        root.service.setScheme(scheme.id, scheme.accent, Schemes.rampsOf(scheme.id));
        root.services.profile.setMode(scheme.light ? "light" : "dark");
    }

    Group {
        kit: root.kit
        title: root.tr("Palette")

        Flow {
            width: parent?.width ?? 0
            spacing: 40

            Column {
                spacing: 6

                GlyphLabel {
                    text: "nothing"
                    color: root.kit.subfg
                }
                Swatch {
                    kit: root.kit
                    name: root.tr("none")
                    fill: root.kit.dark ? "#000000" : "#e9e9e9"
                    dot: root.service?.shipped || root.kit.accent
                    now: root.service?.scheme === ""
                    onPicked: root.service.setScheme("", "", {})
                }
            }
            Repeater {
                model: Schemes.groups

                Column {
                    id: block

                    required property string modelData

                    spacing: 6

                    GlyphLabel {
                        text: block.modelData === "more" ? root.tr("more") : block.modelData
                        color: root.kit.subfg
                    }
                    Row {
                        Repeater {
                            model: Schemes.all.filter(s => s.group === block.modelData)

                            Swatch {
                                id: swatch

                                required property var modelData

                                kit: root.kit
                                name: swatch.modelData.name
                                fill: swatch.modelData.ramp[1]
                                dot: swatch.modelData.accent
                                now: root.service?.scheme === swatch.modelData.id
                                onPicked: root.wear(swatch.modelData)
                            }
                        }
                    }
                }
            }
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Wallpaper")

        Choice {
            kit: root.kit
            title: root.tr("look")
            choices: ["dots", "vivid", "mono", "color"].map(value => ({ value: value, text: root.tr(value) }))
            value: root.services?.taskbar?.get("wallLook")
            onPicked: value => root.services.taskbar.set("wallLook", value)
        }
        Pill {
            kit: root.kit
            text: root.tr("Choose wallpaper")
            onClicked: root.services.wallpaper.pickerAsked()
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Accent color")

        Item {
            width: parent?.width ?? 0
            height: 92

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 14

                Repeater {
                    model: root.colors

                    // A dot; the chosen one has a ring
                    Rectangle {
                        id: dot

                        required property string modelData
                        readonly property bool chosen: !root.service?.automatic && dot.modelData === root.accent

                        width: 52
                        height: 52
                        radius: 26
                        color: "transparent"
                        border.width: dot.chosen || area.containsMouse ? 2 : 0
                        border.color: dot.chosen ? root.kit.fg : root.kit.mutedFg

                        Rectangle {
                            anchors.centerIn: parent
                            width: 38
                            height: 38
                            radius: 19
                            color: dot.modelData
                        }
                        Tap {
                            id: area

                            anchors.fill: parent
                            out: 4 // The chosen one has such a ring already
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.service.pick(dot.modelData)
                        }
                    }
                }
            }
        }
        Toggle {
            kit: root.kit
            title: root.tr("From the wallpaper")
            sub: root.tr("The strongest color of the picture")
            on: Boolean(root.service?.automatic)
            onMoved: v => root.service.setAutomatic(v)
        }
        Level {
            kit: root.kit
            icon: "palette"
            title: root.tr("Tint")
            level: (root.service?.tint ?? 0) / 100
            onMoved: v => {
                root.wanted = Math.round(v * 100);
                root.service.previewTint(root.wanted);
                settle.restart();
            }
        }
        Entry {
            id: hex

            kit: root.kit
            title: root.tr("Own color")
            hint: root.service?.shipped ?? ""
            fieldWidth: 150
            text: root.accent
            input.maximumLength: 7
            wrong: !/^#[0-9a-f]{6}$/i.test(text)
            onAccepted: {
                if (!wrong)
                    root.service.pick(text);
            }
        }
        ResetPill {
            kit: root.kit
            usable: Boolean(root.service?.changed) || root.service?.tint > 0
            onClicked: root.service.reset()
        }
    }
}
