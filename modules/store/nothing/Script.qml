// SPDX-License-Identifier: GPL-3.0-or-later
// A program made by other users: its build file, and what changed since last time, before it is built
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import "parts" as Parts
import "parts/parts" as Dots

Rectangle {
    id: root

    property var ui: null
    readonly property var script: ui.model.script
    property int file: 0
    readonly property var open: script?.files?.[file] ?? null
    signal done

    visible: script !== null
    color: ui.base
    onScriptChanged: {
        file = 0;
        if (script)
            no.forceActiveFocus();
        else
            root.done();
    }
    Keys.onEscapePressed: root.ui.model.answerScript(false)
    Accessible.role: Accessible.Dialog
    Accessible.name: title.text

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onWheel: wheel => wheel.accepted = true
    }

    Column {
        id: head

        x: 24
        y: 24
        width: parent.width - 48
        spacing: 12

        Dots.Digits {
            id: title

            width: parent.width
            elide: Text.ElideRight
            ui: root.ui
            size: 30
            text: (root.script?.verb === "update" ? root.ui.model.tr("Update %1?") : root.ui.model.tr("Install %1?")).arg(root.script?.name ?? "")
        }

        Row {
            spacing: 10

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 8
                height: 8
                radius: 4
                color: root.ui.red
            }

            Dots.Words {
                ui: root.ui
                size: 14
                text: root.ui.model.aurWarning
            }
        }

        Repeater {
            model: root.script?.notes ?? []

            Dots.Words {
                required property string modelData

                width: head.width
                ui: root.ui
                color: root.ui.soft
                wrapMode: Text.Wrap
                text: root.ui.model.tr(modelData)
            }
        }

        Row {
            spacing: 18

            Repeater {
                model: root.script?.files ?? []

                Parts.Tag {
                    required property var modelData
                    required property int index

                    ui: root.ui
                    current: root.file === index
                    text: modelData.name
                    onClicked: root.file = index
                }
            }
        }

        Dots.Words {
            ui: root.ui
            size: 12
            color: root.ui.dim
            text: root.script?.first ? root.ui.model.tr("What will be run on this computer") : root.open?.diff ? root.ui.model.tr("What changed since last time") : root.ui.model.tr("Nothing changed since last time")
        }
    }

    Rectangle {
        x: 24
        y: head.y + head.height + 12
        width: parent.width - 48
        height: foot.y - y - 16
        radius: 16
        color: root.ui.card
        border.color: root.ui.line

        Flickable {
            anchors.fill: parent
            anchors.margins: 14
            clip: true
            contentWidth: code.width
            contentHeight: code.height
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: Dots.Bar {
                ui: root.ui
            }

            Text {
                id: code

                textFormat: Text.PlainText
                color: root.ui.text
                font.family: root.ui.monoFont
                font.pixelSize: 12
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

        Parts.Key {
            id: no

            ui: root.ui
            text: root.ui.model.tr("Cancel")
            onClicked: root.ui.model.answerScript(false)
        }

        Parts.Key {
            ui: root.ui
            current: true
            text: root.script?.verb === "update" ? root.ui.model.tr("Update") : root.ui.model.tr("Install")
            onClicked: root.ui.model.answerScript(true)
        }
    }
}
