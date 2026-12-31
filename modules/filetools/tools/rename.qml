// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../parts"

Tool {
    id: rename

    property var items: []
    property int changes: 0
    property int problems: 0
    readonly property bool byPattern: way.value === "pattern"
    readonly property var rule: ({
            way: way.value, find: find.text, put: rename.byPattern ? pattern.text : put.text, regex: regex.on, exact: exact.on,
            start: Number(start.text) || 1, caps: caps.value, part: part.value
        })

    title: Desk.tr("Rename several")
    size: Qt.size(780, 640)
    showsFiles: false
    spacing: 12
    onRuleChanged: later.restart()
    Component.onCompleted: find.take()

    Timer {
        id: later

        property int turn: 0

        interval: 60
        running: true
        onTriggered: {
            const mine = ++later.turn;
            Desk.ask("preview", { rule: rename.rule }, a => {
                if (mine !== later.turn || !a.ok)
                    return;
                rename.items = a.items;
                rename.changes = a.changes;
                rename.problems = a.problems;
            });
        }
    }

    RowLayout {
        spacing: 12

        Choice {
            id: way

            Layout.preferredWidth: 260
            options: [[Desk.tr("Find and replace"), "replace"], [Desk.tr("New names"), "pattern"]]
        }

        Entry {
            id: find

            visible: !rename.byPattern
            Layout.fillWidth: true
            hint: Desk.tr("Find")
        }

        Entry {
            id: put

            visible: !rename.byPattern
            Layout.fillWidth: true
            hint: Desk.tr("Replace with")
        }

        Entry {
            id: pattern

            visible: rename.byPattern
            Layout.fillWidth: true
            hint: Desk.tr("Holiday ###, or {date} {name}")
        }

        Entry {
            id: start

            visible: rename.byPattern
            implicitWidth: 90
            hint: Desk.tr("From 1")
        }
    }

    RowLayout {
        spacing: 20

        Tick {
            id: exact

            visible: !rename.byPattern
            text: Desk.tr("Match capitals")
        }

        Tick {
            id: regex

            visible: !rename.byPattern
            text: Desk.tr("Regular expression")
        }

        Choice {
            id: part

            visible: !rename.byPattern
            Layout.fillWidth: true
            options: [[Desk.tr("Name"), "name"], [Desk.tr("Ending"), "ending"], [Desk.tr("Both"), "both"]]
        }
    }

    RowLayout {
        spacing: 12

        Head {
            text: Desk.tr("Letters")
        }

        Choice {
            id: caps

            Layout.fillWidth: true
            options: [[Desk.tr("As they are"), ""], [Desk.tr("all small"), "lower"], [Desk.tr("ALL BIG"), "upper"], [Desk.tr("Every Word"), "title"], [Desk.tr("First letter"), "first"]]
        }
    }

    Card {
        Layout.fillWidth: true
        Layout.fillHeight: true

        Rows {
            anchors.fill: parent
            anchors.margins: 8
            model: rename.items

            delegate: Item {
                id: line

                required property var modelData
                readonly property bool changed: line.modelData.to !== line.modelData.name

                width: ListView.view.width
                height: 34

                Word {
                    x: 12
                    width: parent.width / 2 - 24
                    anchors.verticalCenter: parent.verticalCenter
                    text: line.modelData.name
                    soft: line.changed
                    elide: Text.ElideMiddle
                }

                Word {
                    x: parent.width / 2
                    width: parent.width / 2 - 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: line.modelData.problem ? `${line.modelData.to || "–"} · ${Desk.tr(line.modelData.problem)}` : line.changed ? line.modelData.to : ""
                    color: line.modelData.problem ? Style.bad : Style.text
                    elide: Text.ElideMiddle
                    font.weight: Font.DemiBold
                }
            }
        }
    }

    Foot {
        note: rename.problems > 0 ? Desk.tr("%1 names do not work yet").arg(rename.problems) : Desk.tr("%1 of %2 get a new name").arg(rename.changes).arg(Desk.files.length)
        go: Desk.tr("Rename")
        ready: rename.changes > 0 && rename.problems === 0
        onDone: Desk.ask("rename", { rule: rename.rule }, a => {
            if (!a.ok)
                return;
            Desk.files = a.files;
            find.text = put.text = pattern.text = "";
            caps.chosen = 0;
            undo.visible = true;
            later.restart();
        })

        Push {
            id: undo

            visible: false
            text: Desk.tr("Undo")
            onClicked: Desk.ask("undo", {}, a => {
                if (!a.ok)
                    return;
                Desk.files = a.files;
                undo.visible = false;
                later.restart();
            })
        }

        Push {
            text: Desk.tr("Close")
            onClicked: Qt.quit()
        }
    }
}
