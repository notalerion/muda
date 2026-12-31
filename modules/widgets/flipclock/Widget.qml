// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Row {
    id: root

    property var w
    readonly property bool light: root.w.settings.plate === "light"

    spacing: 14

    Now {
        id: now

        live: root.w.live
    }

    // One half of a plate with its half of the number
    component Half: Item {
        id: half

        property string text
        property bool lower: false

        width: 208
        height: 104
        clip: true

        Rectangle {
            y: half.lower ? -104 : 0
            width: 208
            height: 208
            radius: 18
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: root.light ? "#ffffff" : "#262626"
                }
                GradientStop {
                    position: 1
                    color: root.light ? "#e2e2e2" : "#101010"
                }
            }

            Ink {
                width: 208
                height: 208
                y: 8
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                face: "tall"
                px: 196
                tone: root.light ? "#141414" : "#ececec"
                text: half.text
            }
        }
    }

    // The upper half of the old number falls, and is the lower half of the new one
    component Plate: Item {
        id: plate

        property string text
        property string old: text
        property string shown: text
        property real fall: 180

        width: 208
        height: 208
        onTextChanged: {
            plate.old = plate.shown;
            plate.shown = plate.text;
            if (root.w.live && plate.old !== "")
                turn.restart();
        }

        NumberAnimation {
            id: turn

            target: plate
            property: "fall"
            from: 0
            to: 180
            duration: Kit.look.time(520)
            easing.type: Easing.InOutQuad
        }

        Half {
            text: plate.shown
        }
        Half {
            y: 104
            lower: true
            text: turn.running ? plate.old : plate.shown
        }
        Half {
            visible: turn.running && plate.fall < 90
            text: plate.old
            transform: Rotation {
                origin.x: 104
                origin.y: 104
                axis: Qt.vector3d(1, 0, 0)
                angle: -plate.fall
            }
        }
        Half {
            visible: turn.running && plate.fall >= 90
            y: 104
            lower: true
            text: plate.shown
            transform: Rotation {
                origin.x: 104
                origin.y: 0
                axis: Qt.vector3d(1, 0, 0)
                angle: 180 - plate.fall
            }
        }
        Rectangle {
            y: 102
            width: 208
            height: 4
            color: root.light ? "#b8b8b8" : "#000000"
        }
    }

    Plate {
        text: Qt.formatTime(now.date, root.w.settings.twelve ? "h AP" : "HH").split(" ")[0]
    }
    Plate {
        text: Qt.formatTime(now.date, "mm")
    }
}
