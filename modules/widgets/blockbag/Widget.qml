// SPDX-License-Identifier: GPL-3.0-or-later
// The user where the player stands, what the computer has left as armour, and 36 programs
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    property string pointed: ""

    Stats {
        id: stats

        system: root.w.services.system
        live: root.w.live
    }
    Programs {
        id: programs

        apps: root.w.services.apps
        all: true
    }

    PixPanel {
        anchors.fill: parent
    }

    Repeater {
        model: ["helmet", "chestplate", "leggings", "boots"]

        delegate: Item {
            id: piece

            required property int index
            required property string modelData

            x: 7
            y: 7 + 18 * piece.index

            PixSlot {
                w: root.w
            }
            PixArt {
                x: 1
                y: 1
                width: 16
                height: 16
                opacity: 0.5
                name: "slot-" + piece.modelData
            }
        }
    }

    Rectangle {
        x: 26
        y: 7
        width: 72
        height: 72
        color: "#ffffff"

        Rectangle {
            width: 71
            height: 71
            color: "#373737"
        }
        Rectangle {
            x: 1
            y: 1
            width: 70
            height: 70
            color: "#000000"

            Image {
                anchors.fill: parent
                source: {
                    const from = String(root.w.services.system?.avatar ?? "");
                    return from.startsWith("/") ? "file://" + from : from;
                }
                sourceSize: Qt.size(70 * root.w.unit, 70 * root.w.unit)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
        }
    }

    component Line: Column {
        id: line

        property string name
        property real value
        property color tone

        spacing: 2

        Pix {
            w: root.w
            tone: "#404040"
            shadow: false
            text: line.name
        }
        Rectangle {
            width: 66
            height: 5
            color: "#373737"

            Rectangle {
                x: 1
                y: 1
                width: Math.round(64 * line.value)
                height: 3
                color: line.tone
            }
        }
    }

    Column {
        x: 103
        y: 9
        spacing: 5

        Pix {
            w: root.w
            tone: "#404040"
            shadow: false
            room: 66
            text: root.w.services.system?.user ?? ""
        }
        Line {
            name: root.w.tr("CPU")
            value: stats.cpu
            tone: "#d53a3a"
        }
        Line {
            name: root.w.tr("Memory")
            value: stats.memory
            tone: "#4fa3e0"
        }
        Line {
            name: root.w.tr("Disk")
            value: stats.disk
            tone: "#7fcf3a"
        }
    }

    Repeater {
        model: 36

        delegate: PixSlot {
            id: slot

            required property int index

            x: 7 + 18 * (slot.index % 9)
            y: slot.index < 27 ? 83 + 18 * Math.floor(slot.index / 9) : 141
            w: root.w
            // The lower row is the bar
            app: programs.list[slot.index < 27 ? slot.index + 9 : slot.index - 27] ?? ""
            onOverChanged: {
                if (slot.over)
                    root.pointed = slot.app;
                else if (root.pointed === slot.app)
                    root.pointed = "";
            }
        }
    }

    // Its name, as the game tells it
    Rectangle {
        visible: root.pointed !== ""
        x: Math.round((root.width - width) / 2)
        y: 66
        width: name.width + 8
        height: 15
        color: "#f0100010"
        border.width: 1
        border.color: "#5000a0"

        Pix {
            id: name

            x: 4
            y: 4
            w: root.w
            room: 150
            text: (root.w.services.apps?.entries ?? []).find(a => a.id === root.pointed)?.name ?? root.pointed
        }
    }
}
