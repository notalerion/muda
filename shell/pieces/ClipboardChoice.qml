// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at ClipPanel.qml, Plain.qml and ClipboardContent.qml in slots/clipboard, which had this once each
// The clipboard history without a look: what is shown, which one is chosen, the keys, and why nothing is shown.
// The style gives its `list` this `model`, sends its keys to press(), and closes at done().
import QtQuick
import Quickshell

QtObject {
    id: root

    required property var past
    required property bool open
    property ListView list: null
    property var entries: root.usable ? root.past.items : []
    property string typed: ""
    property var fits: entry => true

    signal done()

    property int at: 0
    property string held: ""
    readonly property bool usable: root.past.available && root.past.enabled
    readonly property bool clearable: root.usable && root.past.items.some(entry => !entry.pinned)
    readonly property var view: Find.find(root.entries.filter(root.fits), root.typed, entry => entry.text)
    readonly property var current: root.view[root.at] ?? null
    readonly property string lacking: !root.past.available ? "programs"
        : !root.past.enabled ? "off"
        : root.view.length > 0 ? ""
        : root.past.error !== "" ? "failed"
        : root.entries.length > 0 ? "unmatched"
        : root.past.busy ? "reading"
        : "empty"
    readonly property ScriptModel model: KeyedRows {
        objectProp: "thing"
        rows: root.view.map(entry => Object.assign({}, entry, { thing: root.thingOf(entry) }))
    }

    function start(): void {
        root.toTop();
        root.list?.positionViewAtBeginning();
        root.past.refresh();
    }

    function choose(index: int): void {
        root.at = Math.max(0, Math.min(index, root.view.length - 1));
        root.held = root.thingOf(root.view[root.at]);
    }

    function thingOf(entry: var): string {
        return String(entry?.key ?? "").split(":").pop();
    }

    function toTop(): void {
        root.held = "";
        root.at = 0;
    }

    function follow(): void {
        if (root.held === "")
            return root.toTop();
        const there = root.view.findIndex(entry => root.thingOf(entry) === root.held);
        root.choose(there < 0 ? root.at : there);
    }

    function paste(entry: var): void {
        if (!root.open || !entry)
            return;
        root.done();
        root.past.paste(entry.key);
    }

    function pasteWords(entry: var): void {
        if (!root.open || entry?.kind !== "text")
            return;
        root.done();
        root.past.pasteWords(entry.key);
    }

    function take(entry: var, modifiers: int): void {
        if (modifiers & Qt.ShiftModifier)
            root.pasteWords(entry);
        else
            root.paste(entry);
    }

    function pin(entry: var): void {
        if (entry)
            root.past.setPinned(entry.key, !entry.pinned);
    }

    function remove(entry: var): void {
        if (entry)
            root.past.remove(entry.key);
    }

    function switchOn(heldDown: bool): void {
        if (root.open && !heldDown)
            root.past.setEnabled(true);
    }

    function press(event: var): void {
        const key = event.key;
        const ctrl = event.modifiers & Qt.ControlModifier;
        if (key === Qt.Key_Escape)
            root.done();
        else if ((key === Qt.Key_Return || key === Qt.Key_Enter) && root.lacking === "off")
            root.switchOn(event.isAutoRepeat);
        else if (key === Qt.Key_Return || key === Qt.Key_Enter)
            root.take(root.current, event.modifiers);
        else if (key === Qt.Key_Down || ctrl && key === Qt.Key_J)
            root.choose(root.at + 1);
        else if (key === Qt.Key_Up || ctrl && key === Qt.Key_K)
            root.choose(root.at - 1);
        else if (key === Qt.Key_PageDown || key === Qt.Key_PageUp)
            root.choose(root.at + (key === Qt.Key_PageDown ? 6 : -6));
        else if (ctrl && key === Qt.Key_P)
            root.pin(root.current);
        else if (key === Qt.Key_Delete && !ctrl) {
            if (!event.isAutoRepeat && !root.current?.pinned)
                root.remove(root.current);
        } else
            return;
        event.accepted = true;
    }

    onTypedChanged: root.toTop()
    onViewChanged: root.follow()
    onAtChanged: root.list?.positionViewAtIndex(root.at, ListView.Contain)

    readonly property Reads reads: Reads {
        of: root.past
    }
}
