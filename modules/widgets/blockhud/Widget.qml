// SPDX-License-Identifier: GPL-3.0-or-later
// Hearts and food: what is left of the memory, the battery, the disk or the day.
// The level is the hour, the green line how much of the day is gone
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w

    // What is left of it
    function part(what: string): real {
        const power = root.w.services.power;
        if (what === "battery" && power?.hasBattery)
            return power.batteryPercent / 100;
        if (what === "day")
            return 1 - (now.date.getHours() * 60 + now.date.getMinutes()) / 1440;
        return 1 - (what === "memory" ? stats.memory : stats.disk);
    }

    Stats {
        id: stats

        system: root.w.services.system
        live: root.w.live
    }
    Programs {
        id: programs

        apps: root.w.services.apps
    }
    Now {
        id: now

        live: root.w.live
    }

    component Ten: Row {
        id: ten

        property string name
        property string empty: ""
        property real value

        spacing: -1

        Repeater {
            model: 10

            delegate: Item {
                id: one

                required property int index
                // Halves, as in the game
                readonly property real part: Math.max(0, Math.min(1, Math.round(ten.value * 20) / 2 - one.index))

                width: 9
                height: 9

                PixArt {
                    width: 9
                    height: 9
                    name: ten.empty
                }
                Item {
                    x: ten.LayoutMirroring.enabled ? 9 - width : 0
                    width: one.part === 1 ? 9 : one.part > 0 ? 5 : 0
                    height: 9
                    clip: true

                    PixArt {
                        x: -parent.x
                        width: 9
                        height: 9
                        name: ten.name
                    }
                }
            }
        }
    }

    Ten {
        name: "heart"
        empty: "heart-empty"
        value: root.part(root.w.settings.hearts)
    }
    Ten {
        x: 101
        name: "food"
        empty: "food-empty"
        value: root.part(root.w.settings.food)
        LayoutMirroring.enabled: true
    }

    PixArt {
        y: 12
        width: 182
        height: 5
        name: "level-empty"
    }
    Item {
        y: 12
        width: Math.round(182 * (now.date.getHours() * 60 + now.date.getMinutes()) / 1440)
        height: 5
        clip: true

        PixArt {
            width: 182
            height: 5
            name: "level"
        }
    }
    Pix {
        x: Math.round((root.width - width) / 2)
        y: 5
        w: root.w
        tone: "#80ff20"
        outline: true
        text: now.date.getHours()
    }

    PixArt {
        y: 19
        width: 182
        height: 22
        name: "hotbar"
    }
    Repeater {
        model: 9

        delegate: PixSlot {
            id: slot

            required property int index

            x: 2 + 20 * slot.index
            y: 21
            z: slot.over ? 1 : 0
            w: root.w
            app: programs.list[slot.index] ?? ""
            framed: false

            PixArt {
                visible: slot.over
                x: -3
                y: -3
                width: 24
                height: 24
                name: "hotbar-chosen"
            }
        }
    }
}
