// SPDX-License-Identifier: GPL-3.0-or-later
// From: os/installer/ui/Main.qml, moved as it was
import QtQuick

Column {
    id: paper

    required property var app

    // Covered while it is typed again, so that it comes from the paper and not from the screen
    readonly property bool covered: app.confirmed !== "" || again.input.activeFocus

    spacing: 26

    Grid {
        width: parent.width
        columns: 4
        spacing: 10

        Repeater {
            model: app.recovery.split("-")

            Rectangle {
                id: group

                required property int index
                required property string modelData

                width: (parent.width - 30) / 4
                height: 78
                radius: 10
                color: "#0affffff"
                border.color: "#1cffffff"

                Words {
                    x: 14
                    y: 10
                    text: group.index + 1
                    color: "#8f8f94"
                    font.pixelSize: 13
                }
                Words {
                    x: 14
                    y: 34
                    text: paper.covered ? "••••••••" : group.modelData
                    font.family: "monospace"
                    font.pixelSize: 22
                }
            }
        }
    }
    Column {
        width: parent.width
        spacing: 10

        Field { id: again; width: 357; label: T.tr("Type group %1 from what you wrote down", app.asked); value: app.confirmed; onTyped: t => app.confirmed = t }
        Wrong { wrong: app.wrong; fields: ["key"] }
        Link {
            visible: paper.covered
            text: T.tr("Show the key again")
            font.pixelSize: 14
            onClicked: {
                    again.input.focus = false;
                    app.confirmed = "";
                }
        }
    }
}
