// SPDX-License-Identifier: GPL-3.0-or-later
// Find and replace, floating over the text
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Rectangle {
    id: root

    property var ui: null
    property bool replacing: false
    property bool exact: false
    property bool around: true
    property bool lost: false
    readonly property alias what: find.text

    function show(replace: bool): void {
        const picked = root.ui.area.selectedText;
        if (picked && !picked.includes("\u2029") && picked.length < 200)
            find.text = picked;
        root.replacing = replace;
        root.visible = true;
        find.input.forceActiveFocus();
        find.input.selectAll();
    }

    function same(text: string): string {
        return root.exact ? text : text.replace(/\u0130/g, "i").toLowerCase();     // that letter would become two
    }

    function next(step: int): bool {
        const area = root.ui.area;
        const text = root.same(area.text), what = root.same(root.what);
        if (!what)
            return false;
        let at = step > 0 ? text.indexOf(what, area.selectionEnd) : area.selectionStart > 0 ? text.lastIndexOf(what, area.selectionStart - 1) : -1;
        if (at < 0 && root.around)
            at = step > 0 ? text.indexOf(what) : text.lastIndexOf(what);
        root.lost = at < 0;
        if (at >= 0)
            area.select(at, at + what.length);
        return at >= 0;
    }

    function replaceOne(): void {
        const area = root.ui.area;
        if (root.what && root.same(area.selectedText) === root.same(root.what)) {
            const at = area.selectionStart;
            area.remove(at, area.selectionEnd);
            area.insert(at, swap.text);
            area.cursorPosition = at + swap.text.length;
        }
        root.next(1);
    }

    // As one step, so one undo takes it back
    function replaceAll(): void {
        const area = root.ui.area, text = area.text;
        const low = root.same(text), what = root.same(root.what);
        if (!what)
            return;
        const parts = [], raw = root.ui.tab.raw();      // the same length as text
        let from = 0, at = low.indexOf(what);
        root.lost = at < 0;
        if (at < 0)
            return;
        while (at >= 0) {
            parts.push(raw.slice(from, at));
            from = at + what.length;
            at = low.indexOf(what, from);
        }
        parts.push(raw.slice(from));
        area.selectAll();
        area.insert(0, "");
        area.remove(0, area.length);
        area.insert(0, parts.join(swap.text));
    }

    function hide(): void {
        root.visible = false;
        root.ui.area.forceActiveFocus();
    }

    component Box: Rectangle {
        id: box

        property alias text: input.text
        property alias input: input
        property string hint: ""
        signal accepted

        width: 260
        height: 32
        radius: 4
        color: root.ui.control
        border.color: root.ui.stroke

        Rectangle {
            anchors.bottom: parent.bottom
            x: 2
            width: parent.width - 4
            height: input.activeFocus ? 2 : 1
            color: input.activeFocus ? root.ui.accentColor : root.ui.dim
        }

        TextInput {
            id: input

            anchors.fill: parent
            anchors.margins: 8
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            color: root.ui.text
            selectionColor: root.ui.accentColor
            selectedTextColor: root.ui.accentInk
            font.family: root.ui.font
            font.pixelSize: 14
            onAccepted: box.accepted()
            Keys.onEscapePressed: root.hide()

            Words {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                visible: input.text === ""
                ui: root.ui
                size: 14
                color: root.ui.dim
                text: box.hint
            }

            HoverHandler {
                cursorShape: Qt.IBeamCursor
            }
        }
    }

    visible: false
    width: 482
    height: replacing ? 88 : 48
    radius: 8
    color: ui.menu
    border.color: ui.stroke

    MouseArea {
        anchors.fill: parent
    }

    Row {
        x: 8
        y: 8
        spacing: 4

        IconButton {
            width: 32
            ui: root.ui
            iconSize: 12
            iconName: root.replacing ? "chevron-up" : "chevron-down"
            hint: root.ui.tr("Replace")
            onClicked: root.replacing = !root.replacing
        }

        Box {
            id: find

            hint: root.ui.tr("Find")
            border.color: root.lost ? "#c42b1c" : root.ui.stroke
            onTextChanged: root.lost = false
            onAccepted: root.next(1)
        }

        IconButton {
            width: 32
            ui: root.ui
            iconSize: 14
            iconName: "down"
            hint: root.ui.tr("Find next")
            onClicked: root.next(1)
        }

        IconButton {
            width: 32
            ui: root.ui
            iconSize: 14
            iconName: "up"
            hint: root.ui.tr("Find previous")
            onClicked: root.next(-1)
        }

        IconButton {
            width: 32
            ui: root.ui
            iconSize: 14
            iconName: "settings"
            hint: root.ui.tr("More options")
            onClicked: more.popup(x, 44)

            Menu {
                id: more

                parent: root
                ui: root.ui
                entries: [{ text: root.ui.tr("Match case"), checked: root.exact, act: () => root.exact = !root.exact }, { text: root.ui.tr("Wrap around"), checked: root.around, act: () => root.around = !root.around }]
            }
        }

        IconButton {
            width: 32
            ui: root.ui
            iconSize: 12
            iconName: "dismiss"
            onClicked: root.hide()
        }
    }

    Row {
        visible: root.replacing
        x: 44
        y: 48
        spacing: 4

        Box {
            id: swap

            hint: root.ui.tr("Replace")
            onAccepted: root.replaceOne()
        }

        IconButton {
            ui: root.ui
            text: root.ui.tr("Replace")
            onClicked: root.replaceOne()
        }

        IconButton {
            ui: root.ui
            text: root.ui.tr("Replace all")
            onClicked: root.replaceAll()
        }
    }
}
