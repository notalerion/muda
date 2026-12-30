// SPDX-License-Identifier: GPL-3.0-or-later
// A program made by other users: its build file, and what changed since last time, before it is built
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import "parts" as Parts

FocusScope {
    id: root

    property var model: null
    property var look: null
    readonly property var script: model.script
    property int file: 0
    readonly property var open: script?.files?.[file] ?? null

    visible: script !== null
    onScriptChanged: {
        file = 0;
        if (script)
            no.forceActiveFocus();
    }
    Keys.onEscapePressed: root.model.answerScript(false)

    Rectangle {
        anchors.fill: parent
        color: "#80000000"

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onWheel: wheel => wheel.accepted = true
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(760, parent.width - 32)
        height: Math.min(640, parent.height - 32)
        radius: 28
        color: root.look.tone("surfaceContainerHigh", "#262b2f", "#e6e8f1")

        Column {
            id: head

            x: 24
            y: 24
            width: parent.width - 48
            spacing: 10

            Parts.Words {
                width: parent.width
                look: root.look
                font.pixelSize: 22
                text: (root.script?.verb === "update" ? root.model.tr("Update %1?") : root.model.tr("Install %1?")).arg(root.script?.name ?? "")
            }

            Parts.Words {
                width: parent.width
                look: root.look
                color: root.look.bad
                wrapMode: Text.Wrap
                text: root.model.aurWarning
            }

            Repeater {
                model: root.script?.notes ?? []

                Parts.Words {
                    required property string modelData

                    width: head.width
                    look: root.look
                    wrapMode: Text.Wrap
                    text: `• ${root.model.tr(modelData)}`
                }
            }

            Row {
                spacing: 6

                Repeater {
                    model: root.script?.files ?? []

                    Parts.Press {
                        required property var modelData
                        required property int index

                        implicitHeight: 36
                        look: root.look
                        chosen: root.file === index
                        text: modelData.name
                        onClicked: root.file = index
                    }
                }
            }

            Parts.Words {
                look: root.look
                color: root.look.dim
                font.pixelSize: 13
                text: root.script?.first ? root.model.tr("What will be run on this computer") : root.open?.diff ? root.model.tr("What changed since last time") : root.model.tr("Nothing changed since last time")
            }
        }

        Rectangle {
            x: 24
            y: head.y + head.height + 10
            width: parent.width - 48
            height: foot.y - y - 16
            radius: 16
            color: root.look.content

            Flickable {
                id: flick

                anchors.fill: parent
                anchors.margins: 14
                clip: true
                contentWidth: code.width
                contentHeight: code.height
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: Parts.Scroller {
                    look: root.look
                }

                Text {
                    id: code

                    textFormat: Text.PlainText
                    color: root.look.text
                    font.family: root.look.monoFont
                    font.pixelSize: 13
                    text: root.open?.diff || root.open?.text || ""
                }
            }
        }

        Row {
            id: foot

            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 24
            spacing: 8

            Parts.Press {
                id: no

                look: root.look
                text: root.model.tr("Cancel")
                onClicked: root.model.answerScript(false)
            }

            Parts.Press {
                look: root.look
                filled: true
                text: root.script?.verb === "update" ? root.model.tr("Update") : root.model.tr("Install")
                onClicked: root.model.answerScript(true)
            }
        }
    }
}
