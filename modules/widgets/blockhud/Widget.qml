// SPDX-License-Identifier: GPL-3.0-or-later
// The arrangement of d-meloper/dmelopers-block-hud (MIT), without its pictures: hearts are of HackerNoon's pixel library (MIT),
// the slots hold the programs pinned to the bar. The level is the hour, the green line how much of the day is gone.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "../kit"

Item {
    id: root

    property var w
    readonly property var system: root.w.services.system
    readonly property var apps: root.w.services.apps
    // Pinned to the bar, else to Start, else one of each everyday kind: the default one,
    // else the one opened most, else by name, so that they stay the same
    readonly property var programs: {
        const own = [root.apps?.pinnedBar, root.apps?.favourites].find(l => l?.length > 0);
        if (own)
            return Array.from(own).map(String).slice(0, 9);
        const used = {};
        for (const a of root.apps?.entries ?? [])
            used[a.id] = a.frequency || 0;
        // A browser may be the default for mail too: the first in the list counts
        const rank = a => defaults.includes(a.id) ? defaults.indexOf(a.id) : 99;
        const all = DesktopEntries.applications.values.slice().sort((a, b) => rank(a) - rank(b) || (used[b.id] ?? 0) - (used[a.id] ?? 0) || (a.id < b.id ? -1 : 1));
        const kinds = ["WebBrowser", "FileManager", "TerminalEmulator", "TextEditor", "Calculator", "Player", "Viewer", "Email", "Game"];
        return kinds.map(k => all.find(a => a.categories.includes(k))?.id ?? "").filter((id, i, l) => id !== "" && l.indexOf(id) === i);
    }
    readonly property real life: {
        const what = root.w.settings.hearts;
        if (what === "battery" && root.w.services.power?.hasBattery)
            return root.w.services.power.batteryPercent / 100;
        return 1 - (Number(what === "disk" ? root.system?.storagePercent : root.system?.memPercent) || 0);
    }
    property list<string> defaults: []
    property bool holding: false

    Process {
        running: true
        command: ["sh", "-c", "xdg-settings get default-web-browser; for t in inode/directory text/plain video/mp4 image/png x-scheme-handler/mailto; do xdg-mime query default $t; done"]

        stdout: StdioCollector {
            onStreamFinished: root.defaults = text.trim().split("\n").map(l => l.replace(/\.desktop$/, ""))
        }
    }

    function hold(on: bool): void {
        if (on === root.holding)
            return;
        root.holding = on;
        root.system?.setStatsActive(on);
    }

    Component.onCompleted: root.hold(root.w.live)
    Component.onDestruction: root.hold(false)

    Connections {
        target: root.w

        function onLiveChanged(): void {
            root.hold(root.w.live);
        }
    }

    Now {
        id: now

        live: root.w.live
    }

    Row {
        x: 8
        y: 4
        spacing: 2

        Repeater {
            model: 10

            delegate: Item {
                id: heart

                required property int index

                width: 20
                height: 20

                Image {
                    id: shape

                    anchors.fill: parent
                    visible: false
                    source: Qt.resolvedUrl("../kit/pixel/heart.svg")
                    sourceSize: Qt.size(48, 48)
                }
                MultiEffect {
                    anchors.fill: parent
                    source: shape
                    brightness: 1
                    colorization: 1
                    colorizationColor: heart.index < Math.round(root.life * 10) ? "#f0282d" : "#2b2b2b"
                }
            }
        }
    }

    Ink {
        anchors.right: parent.right
        anchors.rightMargin: 8
        y: 0
        face: "pixel"
        px: 22
        tone: root.w.settings.tone ?? "white"
        text: Qt.formatTime(now.date, "HH:mm")
    }

    Ink {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 8
        z: 1
        face: "pixel"
        px: 24
        tone: "#80ff20"
        style: Text.Outline
        styleColor: "#000000"
        text: now.date.getHours()
    }

    Rectangle {
        x: 8
        y: 34
        width: parent.width - 16
        height: 10
        color: "#000000"

        Rectangle {
            x: 2
            y: 2
            width: (parent.width - 4) * (now.date.getHours() * 60 + now.date.getMinutes()) / 1440
            height: 6
            color: "#80ff20"
        }

        Repeater {
            model: 17

            delegate: Rectangle {
                required property int index

                x: (index + 1) * parent.width / 18
                width: 2
                height: 10
                color: "#60000000"
            }
        }
    }

    Rectangle {
        x: 6
        y: 52
        width: 508
        height: 64
        color: "#a0101010"
        border.width: 2
        border.color: "#000000"

        Row {
            x: 4
            y: 4

            Repeater {
                model: 9

                delegate: Rectangle {
                    id: slot

                    required property int index
                    readonly property string app: root.programs[slot.index] ?? ""

                    width: 55.5
                    height: 56
                    color: "#60505050"
                    border.width: 3
                    border.color: over.containsMouse && slot.app !== "" ? "#ffffff" : "#8b8b8b"

                    Image {
                        anchors.centerIn: parent
                        width: 36
                        height: 36
                        source: slot.app !== "" ? root.apps.iconFor(slot.app) : ""
                        sourceSize: Qt.size(72, 72)
                        mipmap: true
                    }
                    MouseArea {
                        id: over

                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: slot.app !== ""
                        onClicked: root.apps.launch(slot.app)
                    }
                }
            }
        }
    }
}
