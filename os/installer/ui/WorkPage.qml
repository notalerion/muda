// SPDX-License-Identifier: GPL-3.0-or-later
// From: os/installer/ui/Main.qml, moved as it was
import QtQuick

Column {
    required property var app

    topPadding: 26
    spacing: 18

    Words {
        text: `${app.percent} %`
        font.pixelSize: 84
        font.weight: 600
        font.letterSpacing: -2
    }
    Rectangle {
        width: parent.width
        height: 8
        radius: 4
        color: "#26ffffff"

        Rectangle {
            width: parent.width * app.percent / 100
            height: 8
            radius: 4
            gradient: Gradient {
                orientation: Gradient.Horizontal

                GradientStop {
                    position: 0
                    color: "#8f8f95"
                }
                GradientStop {
                    position: 1
                    color: "#ffffff"
                }
            }
        }
    }
    Column {
        id: list

        // As the steps of muda-install are called
        readonly property var ids: ["verify", "disks", "copy", "drivers", "account", "start"]

        topPadding: 26
        spacing: 13

        Repeater {
            model: ["Checking the USB", "Preparing the disk", "Copying the system", "Drivers and programs for this PC", "Your account", "Start menu"]

            Row {
                id: line

                required property int index
                required property string modelData
                readonly property int ahead: index - list.ids.indexOf(app.doing)

                spacing: 12

                Words {
                    width: 16
                    text: line.ahead < 0 ? "✓" : line.ahead === 0 ? "•" : ""
                    font.pixelSize: 16

                    SequentialAnimation on opacity {
                        running: line.ahead === 0
                        loops: Animation.Infinite
                        alwaysRunToEnd: true

                        NumberAnimation {
                            to: 0.2
                            duration: 700
                        }
                        NumberAnimation {
                            to: 1
                            duration: 700
                        }
                    }
                }
                Words {
                    text: T.tr(line.modelData)
                    color: line.ahead > 0 ? "#6e6e73" : line.ahead === 0 ? "#ffffff" : "#b9b9bc"
                    font.pixelSize: 16
                }
            }
        }
    }
    Words {
        readonly property var names: ({ lists: "Fetching the list of programs", programs: "Fetching programs", driver: "Fetching the driver of the graphics card" })

        visible: app.fetching !== null
        width: parent.width
        text: !app.fetching ? "" : !app.fetching.what ? T.tr("Installing what was fetched") : `${T.tr(names[app.fetching.what])}: ${(app.fetching.size / 1e6).toFixed(1)} MB. ` + T.tr("At most %1 min more, the rest comes later by itself.").replace("%1", app.fetching.minutes)
        color: "#b9b9bc"
        font.pixelSize: 14
        wrapMode: Text.WordWrap
    }
}
