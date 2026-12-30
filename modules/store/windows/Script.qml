// SPDX-License-Identifier: GPL-3.0-or-later
// The build file of a program made by other users, before it is built: what is unusual in it, what changed, the file
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import "kit" as Kit
import "parts" as Parts

Ask {
    id: root

    readonly property var script: ui.model.script
    readonly property var file: script?.files?.[at] ?? null
    readonly property bool compares: (file?.diff ?? "") !== "" && !whole
    property int at: 0
    property bool whole: false

    wide: 680
    risky: true
    shown: script !== null
    title: (script?.verb === "update" ? ui.model.tr("Update %1?") : ui.model.tr("Install %1?")).arg(script?.name ?? "")
    words: `${ui.model.aurWarning} ${script?.first === false ? ui.model.tr("Below is what changed in its build file since last time.") : ui.model.tr("Below is the file that builds it on this computer.")}`
    accept: script?.verb === "update" ? ui.model.tr("Update") : ui.model.tr("Install")
    cancel: ui.model.tr("Cancel")
    onScriptChanged: {
        at = 0;
        whole = false;
    }
    onAnswered: yes => ui.model.answerScript(yes)

    Repeater {
        model: root.script?.notes ?? []

        Item {
            id: note

            required property string modelData

            width: parent.width
            height: noteWords.height

            Glyph {
                y: 1
                ui: root.ui
                name: "warning"
                color: root.ui.warn
            }

            Kit.Words {
                id: noteWords

                x: 28
                width: parent.width - x
                wrapMode: Text.Wrap
                ui: root.ui
                size: 14
                text: root.ui.model.tr(note.modelData)
            }
        }
    }

    Row {
        spacing: 4

        Repeater {
            model: root.script?.files ?? []

            Parts.PushButton {
                required property var modelData
                required property int index

                ui: root.ui
                flat: true
                checked: root.at === index
                text: modelData.name
                onClicked: root.at = index
            }
        }

        Parts.PushButton {
            visible: (root.file?.diff ?? "") !== ""
            ui: root.ui
            flat: true
            text: root.whole ? root.ui.model.tr("Only what changed") : root.ui.model.tr("The whole file")
            onClicked: root.whole = !root.whole
        }
    }

    Rectangle {
        width: parent.width
        height: Math.max(80, Math.min(300, root.height - 380, lines.contentHeight + 16))
        radius: 4
        color: root.ui.dark ? "#1a1a1a" : "#ffffff"
        border.color: root.ui.controlStroke

        ListView {
            id: lines

            anchors.fill: parent
            anchors.margins: 8
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: ((root.compares ? root.file?.diff : root.file?.text) ?? "").split("\n")
            ScrollBar.vertical: Kit.Bar {
                ui: root.ui
            }

            delegate: Rectangle {
                id: line

                required property string modelData
                readonly property string sign: root.compares ? modelData.charAt(0) : ""

                width: lines.width - 10
                height: code.height
                color: sign === "+" ? Qt.alpha(root.ui.good, 0.16) : sign === "-" ? Qt.alpha(root.ui.bad, 0.16) : "transparent"

                Kit.Words {
                    id: code

                    x: 4
                    width: parent.width - 8
                    wrapMode: Text.WrapAnywhere
                    ui: root.ui
                    size: 12
                    font.family: root.ui.look.monoFont
                    text: line.modelData
                }
            }
        }
    }
}
