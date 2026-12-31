// SPDX-License-Identifier: GPL-3.0-or-later
// From: os/installer/ui/Main.qml, moved as it was
import QtQuick

Column {
    required property var app

    spacing: 10

    Choice {
        fixed: true
        title: app.pc?.name ?? T.tr("One moment")
        text: !app.pc ? "" : T.tr(app.pc.laptop ? "Laptop" : "Desktop PC") + ", " + T.tr(app.pc.known ? "found in the list of devices" : "not in the list of devices")
        chosen: true

        Column {
            y: 10
            width: parent.width

            Repeater {
                model: app.pc?.parts ?? []

                Item {
                    id: part

                    required property var modelData

                    width: parent.width
                    height: 54

                    Words {
                        y: 4
                        text: T.tr(part.modelData.name)
                    }
                    Column {
                        x: 210
                        spacing: 2

                        Words {
                            width: part.width - 210
                            elide: Text.ElideRight
                            wrapMode: Text.NoWrap
                            text: T.tr(part.modelData.what)
                        }
                        Words {
                            text: T.tr(part.modelData.how)
                            color: "#8f8f94"
                            font.pixelSize: 13
                        }
                    }
                }
            }
        }
    }
    Words {
        topPadding: 6
        width: parent.width
        visible: !app.pc?.known
        text: T.tr("A computer that is not in the list works too, with the general drivers. It can be added later with one small file.")
        color: "#a5a5aa"
    }
    Choice {
        many: true
        title: T.tr("Tell Muda by itself whether it worked")
        text: T.tr("The step that failed, the model of this PC, its graphics card and Wi-Fi chip. No names, no files. It goes to a public box at ntfy.sh that anybody can read, and that service sees your internet address.")
        chosen: app.reports
        onPicked: app.reports = !app.reports
    }
}
