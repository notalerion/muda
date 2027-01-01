// SPDX-License-Identifier: GPL-3.0-or-later
// One tab: its text and the file behind it
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "../kit"

Item {
    id: root

    property var ui: null
    property string path: ""
    property string encoding: "UTF-8"
    property string eol: "LF"
    property string known: ""           // the file as we last saw it on disk
    property bool formChanged: false    // other encoding or line ends than on disk
    property bool eolPicked: false      // by the user, for all lines
    property bool ready: true
    property bool writing: false
    property var afterWriting: null
    property real zoom: 1
    property string draftName: `${Quickshell.processId}-${Date.now().toString(36)}${Math.random().toString(36).slice(2, 10)}`
    property bool drafted: false
    readonly property alias area: area
    readonly property string firstLine: area.length > 0 && !path ? area.getText(0, Math.min(area.length, 60)).split("\n")[0].trim().slice(0, 40) : ""
    readonly property string name: path ? path.split("/").pop() : firstLine || ui.tr("Untitled")
    readonly property bool changed: area.textDocument.modified && (path !== "" || area.length > 0) || formChanged
    readonly property string before: area.getText(0, area.cursorPosition)
    readonly property int line: before.split("\n").length
    readonly property int column: before.length - before.lastIndexOf("\n")

    function load(path: string): void {
        root.path = path;
        root.ready = false;
        run.call(["read", path], r => {
            root.ready = true;
            if (r.error) {
                root.path = "";
                // A name that does not exist yet is a new file, as when Windows asks to create it
                if (r.missing) {
                    root.path = path;
                    return;
                }
                return root.ui.refuse(root.ui.tr("%1 cannot be opened: %2.").arg(path).arg(r.error));
            }
            area.text = r.text;
            area.cursorPosition = 0;
            root.encoding = r.encoding;
            root.eol = r.eol;
            root.known = r.stamp;
            root.settled();
            root.ui.remember(path);
        });
    }

    onChangedChanged: root.changed ? draftSoon.restart() : root.forgetDraft()

    function keepDraft(): void {
        if (!root.changed)
            return;
        if (!root.ready || area.inputMethodComposing)
            return draftSoon.restart();
        root.drafted = true;
        root.ui.keepDraft(root.draftName, {
            format: 1,
            path: root.path,
            encoding: root.encoding,
            eol: root.eol,
            known: root.known,
            formChanged: root.formChanged,
            eolPicked: root.eolPicked,
            text: root.raw()
        });
    }

    function forgetDraft(): void {
        draftSoon.stop();
        if (root.drafted)
            root.ui.forgetDraft(root.draftName);
        root.drafted = false;
    }

    function restore(draft: var): void {
        root.draftName = draft.name;
        root.path = draft.path;
        root.encoding = draft.encoding;
        root.eol = draft.eol;
        root.known = draft.known;
        area.text = draft.text;
        area.textDocument.modified = true;
        root.formChanged = draft.formChanged;
        root.eolPicked = draft.eolPicked;
        root.drafted = true;
    }

    Timer {
        id: draftSoon

        interval: 1000
        onTriggered: root.keepDraft()
    }

    function settled(): void {
        area.textDocument.modified = false;
        root.formChanged = false;
        root.eolPicked = false;
    }

    // The text as it is: area.text and getText() turn hard spaces into ordinary ones and U+2028
    // into a line end, only a selection does not
    function raw(): string {
        return root.keepingPlace(() => {
            area.selectAll();
            return area.cursorSelection.text.replace(/\u2029/g, "\n");
        });
    }

    function keepingPlace(act: var): var {
        const flick = view.contentItem, x = flick.contentX, y = flick.contentY;
        const start = area.selectionStart, end = area.selectionEnd, back = area.cursorPosition === start;
        const said = act();
        area.select(back ? end : start, back ? start : end);
        flick.contentX = x;
        flick.contentY = y;
        return said;
    }

    // Qt moves the cursor to the end with every change of readOnly: https://code.qt.io/cgit/qt/qtdeclarative.git/tree/src/quick/items/qquicktextedit.cpp
    function lockText(locked: bool): void {
        root.keepingPlace(() => root.ready = !locked);
    }

    function setForm(encoding: string, eol: string): void {
        if (encoding === root.encoding && eol === root.eol)
            return;
        root.eolPicked = root.eolPicked || eol !== root.eol;
        root.encoding = encoding;
        root.eol = eol;
        root.formChanged = root.path !== "";
        draftSoon.restart();
    }

    function save(then: var): void {
        if (!root.path)
            root.ui.askPlace(root, then);
        else
            root.write(root.path, root.known, then);
    }

    // The dialog has asked already whether an existing file may be replaced
    function saveAs(path: string, then: var): void {
        root.write(path, "any", then);
    }

    function write(path: string, known: string, then: var): void {
        if (!root.ready)
            return;
        root.lockText(true);
        root.writing = true;
        const text = root.raw();
        run.call(["write", path, root.encoding, root.eol, known, root.path, root.eolPicked ? "1" : "0", String(text.length)], r => {
            root.lockText(false);
            root.writing = false;
            const after = root.afterWriting;
            root.afterWriting = null;
            if (r.changed)
                return root.ui.question.ask({
                    title: root.ui.tr("Notepad"),
                    body: root.ui.tr("%1 was changed by another program. Do you want to replace it with your text?").arg(path),
                    answers: [[root.ui.tr("Replace"), () => root.write(path, "any", then)], [root.ui.tr("Cancel"), null]]
                });
            if (r.error)
                return root.ui.refuse(root.ui.tr("%1 was not saved: %2.").arg(path).arg(r.error));
            root.path = path;
            root.known = r.stamp;
            root.settled();
            root.ui.remember(path);
            then?.();
            after?.();
        }, null, text);
    }

    function goTo(line: int): void {
        const lines = area.text.split("\n");
        const n = Math.max(1, Math.min(line || 1, lines.length));
        area.cursorPosition = lines.slice(0, n - 1).join("\n").length + (n > 1 ? 1 : 0);
    }

    anchors.fill: parent
    visible: ui.tab === root

    Helper {
        id: run

        script: Qt.resolvedUrl("textfile.py")
        python: ["python3", "-I"]
    }

    ScrollView {
        id: view

        anchors.fill: parent
        anchors.leftMargin: 4
        ScrollBar.vertical.policy: ScrollBar.AsNeeded

        TextArea {
            id: area

            textFormat: TextEdit.PlainText
            wrapMode: root.ui.options.wrap ? TextEdit.Wrap : TextEdit.NoWrap
            readOnly: !root.ready
            onTextChanged: draftSoon.restart()
            persistentSelection: true
            selectByMouse: true
            leftPadding: 8
            topPadding: 8
            color: root.ui.text
            selectionColor: root.ui.look.ownGround ? root.ui.look.accentColor : "#0078d4"
            selectedTextColor: root.ui.look.ownGround ? root.ui.look.accentInk : "#ffffff"
            font.family: root.ui.options.font || root.ui.mono
            font.pixelSize: Math.max(4, Math.round(root.ui.options.size * 4 / 3 * root.zoom))
            tabStopDistance: metrics.advanceWidth * 8
            background: null

            TextMetrics {
                id: metrics

                font: area.font
                text: " "
            }

            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: point => {
                    const at = area.mapToItem(root, point.position.x, point.position.y);
                    context.popup(at.x, at.y);
                }
            }
        }
    }

    WheelHandler {
        acceptedModifiers: Qt.ControlModifier
        onWheel: event => root.ui.setZoom(root.zoom + (event.angleDelta.y > 0 ? 0.1 : -0.1))
    }

    Menu {
        id: context

        ui: root.ui
        entries: [...root.ui.textActs, null, root.ui.allOfIt]
    }
}
