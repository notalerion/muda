// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import ".."

Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var game: test.game
    readonly property var pads: test.pads
    readonly property var pad: test.pad

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    Group {
        kit: root.kit

        Line {
            kit: root.kit
            visible: root.pads.length === 0
            title: root.tr("No controller found")
            sub: root.tr("Plug one in, or connect it under Bluetooth.")
        }
        Repeater {
            model: root.pads

            Line {
                id: row

                required property var modelData

                kit: root.kit
                icon: "games"
                title: row.modelData.name
                sub: row.modelData.usable ? (({ usb: "USB", bluetooth: "Bluetooth" })[row.modelData.bus] ?? "") : root.tr("This account may not read the controller.")
                value: row.modelData.battery < 0 ? "" : row.modelData.battery + "%"
                actions: [
                    ...(root.pads.length > 1 ? [{ text: root.tr("Test"), off: root.game?.shown === row.modelData.id, run: () => root.game.watch(row.modelData.id) }] : []),
                    ...(row.modelData.rumble ? [{ text: root.tr("Vibrate"), off: root.game?.shaking, run: () => root.game.shake(row.modelData.id) }] : [])
                ]
            }
        }
    }

    Group {
        kit: root.kit
        visible: root.pad !== null
        title: root.tr("Test")

        Item {
            width: parent.width
            height: 342

            PadTest {
                id: test

                y: 12
                lowerY: 184
                services: root.services
                tr: text => root.tr(text)
                nameFont: Qt.font({ family: root.kit?.monoFont ?? "Space Mono", pixelSize: 12, letterSpacing: 1.68, capitalization: Font.AllUppercase })
                keyFont: test.nameFont
                fg: root.kit?.fg ?? "#f2f2f2"
                soft: root.kit?.subfg ?? "#8c8c8c"
                accent: root.kit?.accent ?? "#d71921"
                lit: test.fg
                litInk: root.kit?.ink ?? "#000000"
                face: root.kit?.tile ?? "#1a1a1a"
                gauge: Row {
                    id: dots

                    property real level: 0

                    spacing: 6

                    Repeater {
                        model: 16

                        Rectangle {
                            required property int index

                            width: 8
                            height: 8
                            radius: 4
                            color: (index < Math.round(dots.level * 16) ? root.kit?.fg : root.kit?.trackBg) ?? "#262626"
                        }
                    }
                }
            }
        }
    }

    Line {
        kit: root.kit
        visible: (root.game?.error ?? "") !== ""
        bad: true
        title: root.tr("That did not work")
        sub: root.game?.error ?? ""
    }
}
