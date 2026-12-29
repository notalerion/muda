// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// The "Custom colors" dialog of Windows: a field of hue and saturation, the brightness, HEX and RGB,
// the colour before and after, and one taken from the screen
Dialog {
    id: root

    property string before: "#0078d4"
    property real hue: 0
    property real saturation: 1
    property real brightness: 1
    readonly property color current: Qt.hsva(root.hue, root.saturation, root.brightness, 1)
    readonly property string hex: root.current.toString().toLowerCase()
    readonly property var capture: root.page?.services?.capture ?? null
    property bool picking: false

    signal picked(colour: string)

    function set(colour: string): void {
        if (!/^#[0-9a-f]{6}$/i.test(colour))
            return;
        const c = Qt.color(colour);
        if (c.hsvHue >= 0)
            root.hue = c.hsvHue;
        root.saturation = c.hsvSaturation;
        root.brightness = c.hsvValue;
    }

    function start(colour: string): void {
        root.before = colour;
        root.set(colour);
        root.open();
    }

    title: root.page?.tr("Choose an accent color") ?? ""
    accept: root.page?.tr("OK") ?? ""
    onAccepted: root.picked(root.hex)

    Connections {
        target: root.capture

        function onColorPicked(colour: string): void {
            if (root.picking)
                root.set(colour.toLowerCase());
            root.picking = false;
        }
    }

    Row {
        spacing: 12

        Rectangle {
            id: field

            width: 256
            height: 200
            gradient: Gradient {
                orientation: Gradient.Horizontal

                GradientStop { position: 0; color: "#ff0000" }
                GradientStop { position: 1 / 6; color: "#ffff00" }
                GradientStop { position: 2 / 6; color: "#00ff00" }
                GradientStop { position: 3 / 6; color: "#00ffff" }
                GradientStop { position: 4 / 6; color: "#0000ff" }
                GradientStop { position: 5 / 6; color: "#ff00ff" }
                GradientStop { position: 1; color: "#ff0000" }
            }

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0; color: "#00ffffff" }
                    GradientStop { position: 1; color: "#ffffffff" }
                }
            }
            Rectangle {
                x: root.hue * field.width - width / 2
                y: (1 - root.saturation) * field.height - height / 2
                width: 14
                height: 14
                radius: 7
                color: "transparent"
                border.width: 2
                border.color: "#000000"
            }
            MouseArea {
                anchors.fill: parent
                preventStealing: true

                function take(x: real, y: real): void {
                    root.hue = Math.max(0, Math.min(0.999, x / width));
                    root.saturation = 1 - Math.max(0, Math.min(1, y / height));
                }

                onPressed: mouse => take(mouse.x, mouse.y)
                onPositionChanged: mouse => take(mouse.x, mouse.y)
            }
        }
        // Before above, after below
        Column {
            Rectangle {
                width: 56
                height: 100
                color: root.before
            }
            Rectangle {
                width: 56
                height: 100
                color: root.current
            }
        }
    }
    Item {
        width: 324
        height: 28

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 12
            radius: 6
            gradient: Gradient {
                orientation: Gradient.Horizontal

                GradientStop { position: 0; color: "#000000" }
                GradientStop { position: 1; color: Qt.hsva(root.hue, root.saturation, 1, 1) }
            }
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            x: root.brightness * (parent.width - width)
            width: 20
            height: 20
            radius: 10
            color: root.current
            border.width: 3
            border.color: root.page?.kit?.fg ?? "#ffffff"
        }
        MouseArea {
            anchors.fill: parent
            preventStealing: true

            function take(x: real): void {
                root.brightness = Math.max(0, Math.min(1, x / width));
            }

            onPressed: mouse => take(mouse.x)
            onPositionChanged: mouse => take(mouse.x)
        }
    }
    Row {
        spacing: 8

        Column {
            spacing: 4

            Label {
                page: root.page
                text: "HEX"
            }
            TextBox {
                id: hexBox

                page: root.page
                width: 96
                text: root.hex
                onTextChanged: {
                    if (hexBox.text.toLowerCase() !== root.hex)
                        root.set(hexBox.text);
                }
            }
        }
        Repeater {
            model: ["r", "g", "b"]

            Column {
                id: channel

                required property string modelData
                required property int index

                spacing: 4

                Label {
                    page: root.page
                    text: channel.modelData.toUpperCase()
                }
                TextBox {
                    id: number

                    page: root.page
                    width: 66
                    text: Math.round(root.current[channel.modelData] * 255)
                    onAccepted: {
                        const v = Number(number.text);
                        if (!Number.isInteger(v) || v < 0 || v > 255)
                            return;
                        const all = [root.current.r, root.current.g, root.current.b];
                        all[channel.index] = v / 255;
                        root.set(Qt.rgba(all[0], all[1], all[2], 1).toString());
                    }
                }
            }
        }
    }
    PushButton {
        page: root.page
        text: root.page?.tr("Pick a color from the screen") ?? ""
        enabled: Boolean(root.capture)
        onClicked: {
            root.picking = true;
            root.capture.colorPicker();
        }
    }
}
