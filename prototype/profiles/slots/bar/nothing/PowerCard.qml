// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/bar/Bar.qml
// The battery and the power modes, and the card that shows them large
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../styles/nothing/glyph"

BarCard {
    id: root

    property Item sign: null
    property bool brightnessHint: false
    readonly property var power: root.bar.services.power
    readonly property bool hasBattery: Boolean(root.power.hasBattery)
    readonly property real charge: Math.max(0, Math.min(1, Number(root.power.batteryPercent ?? 100) / 100))
    readonly property bool charging: Boolean(root.power.charging)
    readonly property bool low: !root.charging && root.charge < 0.15
    readonly property var reserve: root.power.reserve ?? null
    readonly property bool backup: Boolean(root.reserve?.on)
    readonly property var modes: [
        { id: "power-saver", name: root.bar.tr("saver"), what: root.bar.tr("Less power, more hours") },
        { id: "balanced", name: root.bar.tr("balanced"), what: root.bar.tr("As much as the work needs") },
        { id: "performance", name: root.bar.tr("max"), what: root.bar.tr("All this computer can do") }
    ].filter(m => m.id !== "performance" || root.power.hasPerformanceProfile)
    readonly property int mode: Math.max(0, root.modes.findIndex(m => m.id === root.power.profile))
    readonly property string batteryText: {
        if (root.charging)
            return root.bar.tr(root.charge < 1 ? "Charging" : "Fully charged");
        const minutes = Math.round(Number(root.power.secondsLeft ?? 0) / 60);
        return minutes > 0 ? `${root.bar.tr("On battery")} · ${root.power.shortTime(minutes)}` : root.bar.tr("On battery");
    }

    function setMode(index: int): void {
        root.power.setProfile(root.modes[index].id);
    }

    hot: root.hovered || root.sign !== null
    padding: 26
    uprightGravity: Edges.Top | Edges.Right
    lyingGravity: Edges.Bottom | Edges.Left
    onSignChanged: {
        if (root.sign && !root.visible)
            root.at = root.sign.mapToItem(root.bar.ground, root.sign.width, root.sign.height);
    }

    content: Column {
        id: body

        property int peek: -1

        width: 388
        spacing: 18

        Row {
            visible: root.hasBattery
            spacing: 14
            Num { text: Math.round(root.charge * 100); font.pixelSize: 72 }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Lb { text: `% ${root.bar.tr("Battery")}`; color: Theme.fg }
                Lb { text: root.batteryText }
                Lb { visible: root.brightnessHint; text: root.bar.tr("Wheel: brightness") }
            }
        }
        Seg { visible: root.hasBattery; width: parent.width; height: 6; n: 24; f: root.charge; on: root.low ? Theme.red : Theme.fg }

        Lb { topPadding: root.hasBattery ? 6 : 0; text: root.bar.tr("Power mode") }
        Row {
            spacing: (body.width - root.modes.length * 80) / Math.max(1, root.modes.length - 1)

            Repeater {
                model: root.modes

                Column {
                    id: choice

                    required property var modelData
                    required property int index
                    readonly property bool on: root.mode === choice.index
                    spacing: 10

                    Rectangle {
                        width: 80
                        height: 80
                        radius: 40
                        color: choice.on ? Theme.fg : pointer.hovered ? Theme.s3 : Theme.tile("bar")
                        Behavior on color { ColorAnimation { duration: Theme.t } }

                        ModeSteps {
                            anchors.centerIn: parent
                            count: root.modes.length
                            reached: choice.index
                            size: 5
                            least: 8
                            step: 6
                            spacing: 4
                            on: choice.on ? Theme.ink : Theme.fg
                            off: choice.on ? Theme.mute : Theme.s3
                        }
                        HoverHandler {
                            id: pointer

                            cursorShape: Qt.PointingHandCursor
                            onHoveredChanged: {
                                if (hovered)
                                    body.peek = choice.index;
                                else if (body.peek === choice.index)
                                    body.peek = -1;
                            }
                        }
                        TapHandler { onTapped: root.setMode(choice.index) }
                    }
                    Lb { anchors.horizontalCenter: parent.horizontalCenter; text: choice.modelData.name; color: choice.on ? Theme.fg : Theme.grey }
                }
            }
        }
        Lb {
            width: parent.width
            elide: Text.ElideRight
            text: root.modes[body.peek >= 0 ? body.peek : root.mode].what
        }
    }
}
