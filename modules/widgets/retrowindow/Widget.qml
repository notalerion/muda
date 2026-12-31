// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w

    Stats {
        id: stats

        system: root.w.services.system
        live: root.w.live
    }
    Now {
        id: now

        live: root.w.live
    }

    component Bevel: Rectangle {
        id: bevel

        property bool sunk: false

        color: bevel.sunk ? "#808080" : "#000000"

        Rectangle {
            width: parent.width - 1
            height: parent.height - 1
            color: bevel.sunk ? "#808080" : "#ffffff"
        }
        Rectangle {
            x: 1
            y: 1
            width: parent.width - 1
            height: parent.height - 1
            color: bevel.sunk ? "#ffffff" : "#000000"
        }
        Rectangle {
            x: 1
            y: 1
            width: parent.width - 2
            height: parent.height - 2
            color: bevel.sunk ? "#ffffff" : "#c0c0c0"
        }
    }

    Bevel {
        anchors.fill: parent
    }
    Rectangle {
        x: 3
        y: 3
        width: root.width - 6
        height: 13
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0
                color: "#000080"
            }
            GradientStop {
                position: 1
                color: "#1084d0"
            }
        }

        Pix {
            x: 4
            y: 3
            w: root.w
            shadow: false
            text: root.w.tr("My computer")
        }
        Row {
            x: parent.width - 35
            y: 2
            spacing: 1

            Repeater {
                model: ["_", "□", "x"]

                delegate: Bevel {
                    id: key

                    required property string modelData

                    width: 11
                    height: 9

                    Rectangle {
                        visible: key.modelData === "_"
                        x: 3
                        y: 6
                        width: 5
                        height: 1
                        color: "#000000"
                    }
                    Rectangle {
                        visible: key.modelData === "□"
                        x: 2
                        y: 2
                        width: 7
                        height: 5
                        color: "#000000"

                        Rectangle {
                            x: 1
                            y: 2
                            width: 5
                            height: 2
                            color: "#c0c0c0"
                        }
                    }
                    Repeater {
                        model: key.modelData === "x" ? 9 : 0

                        delegate: Rectangle {
                            required property int index

                            x: 3 + (index < 5 ? index : [0, 1, 3, 4][index - 5])
                            y: 2 + (index < 5 ? index : 4 - [0, 1, 3, 4][index - 5])
                            width: 1
                            height: 1
                            color: "#000000"
                        }
                    }
                }
            }
        }
    }

    Column {
        x: 9
        y: 22
        spacing: 5

        Repeater {
            model: [[root.w.tr("CPU"), "cpu"], [root.w.tr("Memory"), "memory"], [root.w.tr("Disk"), "disk"]]

            delegate: Item {
                id: line

                required property var modelData
                readonly property real part: stats[line.modelData[1]]

                width: 162
                height: 19

                Pix {
                    w: root.w
                    shadow: false
                    tone: "#000000"
                    text: line.modelData[0]
                }
                Pix {
                    x: 162 - width
                    w: root.w
                    shadow: false
                    tone: "#000000"
                    text: Math.round(line.part * 100) + "%"
                }
                Bevel {
                    y: 9
                    width: 162
                    height: 10
                    sunk: true

                    Row {
                        x: 2
                        y: 2
                        spacing: 1

                        Repeater {
                            model: 22

                            delegate: Rectangle {
                                required property int index

                                visible: index < Math.round(line.part * 22)
                                width: 6
                                height: 6
                                color: "#000080"
                            }
                        }
                    }
                }
            }
        }
    }
    Pix {
        x: 9
        y: 98
        w: root.w
        shadow: false
        tone: "#000000"
        text: root.w.locale.toString(now.date, "ddd d MMM yyyy")
    }
    Pix {
        x: 171 - width
        y: 98
        w: root.w
        shadow: false
        tone: "#000000"
        text: Qt.formatTime(now.date, "HH:mm")
    }
}
