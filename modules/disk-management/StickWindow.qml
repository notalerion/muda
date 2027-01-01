// SPDX-License-Identifier: GPL-3.0-or-later
// A window that empties a stick: what is on it, the question before, how far it is, and the row of buttons. From: format.qml
pragma ComponentBehavior: Bound

import QtQuick
import "kit"

Frame {
    id: root

    property string step: ""
    property var steps: ({})
    property bool counted: false
    property real done: 0
    property real left: -1
    property string failed: ""
    property string message: root.failed || (root.steps[root.step] ?? "")
    property string heading: ""
    property string instead: ""             // stands alone in the window while there is nothing to show
    property alias buttons: buttons.data
    default property alias lines: rows.data
    readonly property alias rows: rows
    readonly property alias question: question

    function called(s: var): string {
        return s?.volumes.map(v => v.name).find(n => n) || s?.name || root.tr("USB Drive");
    }

    function holds(v: var): string {
        const name = v.name || root.tr("Without a name");
        const state = v.locked ? root.tr("encrypted") : v.used >= 0 ? root.tr("%1 used").arg(Size.words(v.used)) : root.tr("not open, its files are not known");
        return [name, Size.words(v.size), v.fs, state].filter(Boolean).join(" · ");
    }

    function lasts(seconds: real): string {
        if (seconds < 0)
            return root.tr("Working out how long it takes...");
        const minutes = Math.ceil(seconds / 60);
        return minutes < 2 ? root.tr("About a minute left") : minutes < 120 ? root.tr("About %1 minutes left").arg(minutes) : root.tr("About %1 hours left").arg(Math.round(minutes / 60));
    }

    // "" when it is neither gone nor held
    function whyOutOfReach(said: var): string {
        const holders = said.holders ?? [];
        return said.gone ? root.tr("The drive was taken out or changed. Put it in and try again.") : holders.length ? root.tr("%1 is still using the drive. Close it, then try again.").arg(holders.join(", ")) : "";
    }

    function begin(first: string): void {
        root.failed = "";
        root.done = 0;
        root.left = -1;
        root.step = first;
    }

    function heard(said: var): void {
        if (!said.step || root.step === "stopping")
            return;
        root.step = said.step;
        root.done = said.done ?? 0;
        root.left = said.left ?? -1;
    }

    function askToDelete(stick: var, yes: string, then: var): void {
        const lost = stick.volumes.map(v => `• ${root.holds(v)}`).join("\n") || root.tr("There are no volumes on it.");
        question.ask({
            title: root.tr("Delete everything on %1?").arg(root.called(stick)),
            body: `${stick.name || stick.device}, ${Size.words(stick.size)}\n${lost}\n\n${root.tr("This cannot be undone.")}`,
            answers: [[yes, then], [root.tr("Cancel"), null]],
            enter: 1
        });
    }

    function askToStop(title: string, body: string, stop: var): void {
        question.ask({ title, body, answers: [[root.tr("Stop"), stop], [root.tr("Go on"), null]], enter: 1 });
    }

    iconName: "drive-removable-media"
    captions: ["minimize", "close"]
    implicitWidth: 480
    minimumSize: Qt.size(implicitWidth, implicitHeight)
    maximumSize: minimumSize

    Words {
        anchors.verticalCenter: sheet.verticalCenter
        x: 40
        width: parent.width - 80
        visible: root.instead !== ""
        ui: root
        size: 14
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
        text: root.instead
    }

    Flickable {
        id: sheet

        visible: root.instead === ""
        anchors.fill: parent
        anchors.bottomMargin: 80
        contentHeight: rows.height + 24
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: rows

            x: 20
            y: 12
            width: parent.width - 40
            spacing: 8

            Words {
                width: parent.width
                ui: root
                size: 20
                strong: true
                text: root.heading
            }
        }
    }

    Column {
        anchors.left: parent.left
        anchors.leftMargin: 20
        anchors.right: buttons.left
        anchors.rightMargin: 12
        anchors.verticalCenter: buttons.verticalCenter
        spacing: 4

        Words {
            width: parent.width
            ui: root
            size: 13
            wrapMode: Text.Wrap
            maximumLineCount: 4
            color: root.failed ? root.look.bad : root.text
            text: root.message
        }
        Progress {
            visible: root.counted
            width: parent.width
            ui: root
            share: root.done
        }
        Words {
            visible: root.counted
            width: parent.width
            ui: root
            color: root.dim
            text: `${Math.floor(100 * root.done)} % · ${root.lasts(root.left)}`
        }
    }

    Row {
        id: buttons

        anchors.right: parent.right
        anchors.rightMargin: 20
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 20
        spacing: 8
    }

    Shortcut {
        sequence: "Escape"
        enabled: question.asked === null
        onActivated: root.askClose()
    }

    Question {
        id: question

        parent: root.overlay
        ui: root
    }
}
