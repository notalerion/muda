// SPDX-License-Identifier: GPL-3.0-or-later
// Any colour: how strong and how light in the field, which one in the strip below.
// Same file in shell/profiles/services and prototype/profiles/services.
import QtQuick

Item {
    id: root

    property string value: "#ffffff"
    property real radius: 6
    property color line: "#40808080"
    readonly property color own: root.value === "" ? "#ffffff" : root.value
    // Grey has no hue of its own: the strip stays where it was
    property real hue: 0
    property bool held: false

    signal picked(color: string)

    implicitWidth: 260
    implicitHeight: 130

    onOwnChanged: {
        if (!root.held && root.own.hsvHue >= 0 && root.own.hsvSaturation > 0)
            root.hue = root.own.hsvHue;
    }

    function part(value: real, size: real): real {
        return Math.max(0, Math.min(1, value / size));
    }

    Rectangle {
        id: field

        width: parent.width
        height: parent.height - 26
        radius: root.radius
        color: Qt.hsva(root.hue, 1, 1, 1)
        border.width: 1
        border.color: root.line

        Rectangle {
            anchors.fill: parent
            radius: root.radius
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop {
                    position: 0
                    color: "#ffffffff"
                }
                GradientStop {
                    position: 1
                    color: "#00ffffff"
                }
            }
        }
        Rectangle {
            anchors.fill: parent
            radius: root.radius
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: "#00000000"
                }
                GradientStop {
                    position: 1
                    color: "#ff000000"
                }
            }
        }
        Rectangle {
            x: root.own.hsvSaturation * field.width - 7
            y: (1 - root.own.hsvValue) * field.height - 7
            width: 14
            height: 14
            radius: 7
            color: root.own
            border.width: 2
            border.color: root.own.hsvValue > 0.6 && root.own.hsvSaturation < 0.5 ? "black" : "white"
        }
        MouseArea {
            anchors.fill: parent
            preventStealing: true
            onPressed: event => {
                root.held = true;
                pick(event);
            }
            onPositionChanged: event => pick(event)
            onReleased: root.held = false
            onCanceled: root.held = false

            function pick(event: var): void {
                root.picked(Qt.hsva(root.hue, root.part(event.x, width), 1 - root.part(event.y, height), 1).toString());
            }
        }
    }

    Rectangle {
        id: strip

        y: parent.height - 16
        width: parent.width
        height: 14
        radius: 7
        border.width: 1
        border.color: root.line
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "#ff0000" }
            GradientStop { position: 0.167; color: "#ffff00" }
            GradientStop { position: 0.333; color: "#00ff00" }
            GradientStop { position: 0.5; color: "#00ffff" }
            GradientStop { position: 0.667; color: "#0000ff" }
            GradientStop { position: 0.833; color: "#ff00ff" }
            GradientStop { position: 1; color: "#ff0000" }
        }

        Rectangle {
            x: root.hue * strip.width - 7
            y: -1
            width: 16
            height: 16
            radius: 8
            color: Qt.hsva(root.hue, 1, 1, 1)
            border.width: 2
            border.color: "white"
        }
        MouseArea {
            anchors.fill: parent
            preventStealing: true
            onPressed: event => {
                root.held = true;
                pick(event);
            }
            onPositionChanged: event => pick(event)
            onReleased: root.held = false
            onCanceled: root.held = false

            function pick(event: var): void {
                root.hue = Math.min(0.999, root.part(event.x, width));
                root.picked(Qt.hsva(root.hue, Math.max(0.6, root.own.hsvSaturation), Math.max(0.6, root.own.hsvValue), 1).toString());
            }
        }
    }
}
