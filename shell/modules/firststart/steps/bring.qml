// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at network.qml and programs.qml beside it: their list, field and ticked rows, for one more question
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.pieces
import qs.modules.firststart
import qs.modules.look

Item {
    id: page

    required property FirstStart start
    readonly property var service: page.start.all.moveIn
    readonly property string phase: page.service.phase
    readonly property bool skipsWithNext: true
    readonly property string nextText: page.phase === "done" ? Tr.tr("Next") : page.phase === "taking" ? Tr.tr("Go on meanwhile") : Tr.tr("Not now")

    readonly property var rows: ({
            choose: [...page.service.diskRows.map(d => Object.assign({ icon: "folder_copy", run: () => page.service.chooseDisk(d.disk) }, d)), { id: "folder", icon: "folder", title: Tr.tr("Choose a folder or a file"), sub: Tr.tr("A file of Muda is made on the other computer, in Settings, Accounts"), run: () => page.service.chooseFolder() }],
            homes: page.service.personRows.map(h => Object.assign({ icon: "person", run: () => page.service.choosePerson(h.id) }, h)),
            list: page.service.kindRows.map(k => Object.assign({ box: true, run: () => page.service.mark(k.id, !k.marked) }, k, k.full ? { sub: k.full } : {})),
            done: page.service.lastRows.map(r => ({ id: r.id, title: r.title, sub: [r.sub, ...r.notes].join("\n"), told: true }))
        })[page.phase] ?? []

    function unlock(): void {
        if (word.text === "")
            return;
        page.service.open(word.text);
        word.clear();
    }

    onPhaseChanged: word.clear()
    Component.onCompleted: page.service.enter()
    Component.onDestruction: page.service.leave()

    Column {
        id: head

        width: parent.width
        spacing: 8

        LookText {
            width: parent.width
            soft: true
            text: page.service.sentence
        }
        LookText {
            width: parent.width
            visible: text !== ""
            color: Look.bad
            text: page.service.trouble
        }
        Row {
            visible: page.phase === "password"
            spacing: 8

            LookField {
                id: word

                secret: true
                hint: Tr.tr("Password")
                onVisibleChanged: {
                    if (visible)
                        input.forceActiveFocus();
                }
                onAccepted: page.unlock()
            }
            LookButton {
                text: Tr.trCtx("Open", "button")
                enabled: word.text !== ""
                onClicked: page.unlock()
            }
        }
        Column {
            visible: page.service.canStop
            width: parent.width
            spacing: 8

            Rectangle {
                width: parent.width
                height: 4
                radius: 2
                color: Look.line

                Rectangle {
                    width: parent.width * page.service.done
                    height: parent.height
                    radius: parent.radius
                    color: Look.button
                }
            }
            LookText {
                text: page.service.progressText
            }
            LookText {
                width: parent.width
                soft: true
                maximumLineCount: 1
                elide: Text.ElideRight
                text: page.service.now
            }
        }
    }
    LookList {
        anchors {
            top: head.bottom
            topMargin: 12
            bottom: foot.top
            bottomMargin: 12
        }
        width: parent.width
        model: KeyedRows {
            objectProp: "id"
            rows: page.rows
        }

        delegate: LookRow {
            id: row

            required property var modelData

            width: ListView.view.width
            enabled: !row.modelData.off
            opacity: enabled ? 1 : 0.55
            activeFocusOnTab: !row.modelData.told
            icon: row.modelData.icon ?? ""
            box: Boolean(row.modelData.box)
            marks: row.box
            chosen: Boolean(row.modelData.marked)
            title: row.modelData.title
            sub: row.modelData.sub
            onClicked: row.modelData.run?.()
        }
    }
    Item {
        id: foot

        anchors.bottom: parent.bottom
        width: parent.width
        height: buttons.height

        LookText {
            anchors.verticalCenter: parent.verticalCenter
            width: buttons.x - 12
            maximumLineCount: 2
            elide: Text.ElideRight
            color: page.service.fits ? Look.subfg : Look.bad
            text: page.service.roomText
        }
        Row {
            id: buttons

            anchors.right: parent.right
            height: Look.buttonHeight
            spacing: 8

            LookButton {
                visible: ["opening", "password", "homes", "list"].includes(page.phase)
                text: Tr.tr("Choose something else")
                plain: true
                onClicked: page.service.back()
            }
            LookButton {
                visible: page.phase === "list" && page.rows.length > 0
                text: page.service.allMarked ? Tr.tr("Mark none") : Tr.tr("Mark all")
                onClicked: page.service.markAll(!page.service.allMarked)
            }
            LookButton {
                visible: page.phase === "list" && page.rows.length > 0
                enabled: page.service.ready
                text: Tr.tr("Bring them")
                onClicked: page.service.bring()
            }
            LookButton {
                visible: page.service.canStop
                text: Tr.tr("Stop")
                onClicked: page.service.stop()
            }
            LookButton {
                visible: page.phase === "done" && page.service.canTakeBack
                text: Tr.tr("Take it back")
                onClicked: page.service.takeBack()
            }
            LookButton {
                visible: page.phase === "done"
                text: Tr.tr("Bring something else")
                onClicked: page.service.back()
            }
        }
    }
}
