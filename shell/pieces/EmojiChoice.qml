// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the three panels in slots/emoji, which had this once each
// Emoji, kaomoji and symbols without a look: the tab, the lines of the list, which one is chosen, the keys.
// Typing searches, the arrows choose, Enter writes and closes, a click calls source.write() and stays.
import QtQuick

QtObject {
    id: root

    required property var source
    // Where one types: `text` and forceActiveFocus()
    required property var field
    property ListView list: null
    property int emojiInLine: 10
    property int facesInLine: 3
    property bool tabTurns: true

    signal done()

    readonly property var tabs: [{ id: "emoji", text: "Emoji" }, { id: "kaomoji", text: "Kaomoji" }, { id: "symbols", text: "Symbols" }]
    property string tab: "emoji"
    readonly property int tabAt: root.tabs.findIndex(tab => tab.id === root.tab)
    readonly property bool searching: root.field.text.trim() !== ""
    readonly property bool faces: root.tab === "kaomoji" && !root.searching
    readonly property int columns: root.faces ? root.facesInLine : root.emojiInLine
    readonly property var lines: root.source.lines(root.tab, root.field.text, root.columns)
    readonly property bool unmatched: root.searching && root.lines.length === 0
    property var place: ({ line: 0, at: 0 })
    readonly property var chosen: root.lines[root.place.line]?.items[root.place.at] ?? null

    function isAt(line: int, at: int): bool {
        return root.place.line === line && root.place.at === at;
    }

    function start(): void {
        const first = root.source.moved(root.lines, { line: -1, at: 0 }, 0, 1);
        root.place = first.line < 0 ? { line: 0, at: 0 } : first;
        root.list?.positionViewAtBeginning();
    }

    function go(dx: int, dy: int): void {
        root.place = root.source.moved(root.lines, root.place, dx, dy);
        root.list?.positionViewAtIndex(root.place.line, ListView.Contain);
    }

    function show(tab: string): void {
        root.field.text = "";
        root.tab = tab;
        root.field.forceActiveFocus();
    }

    function press(event: var): void {
        const key = event.key;
        if (key === Qt.Key_Escape) {
            root.done();
        } else if (key === Qt.Key_Up || key === Qt.Key_Down) {
            root.go(0, key === Qt.Key_Up ? -1 : 1);
        } else if (key === Qt.Key_Left || key === Qt.Key_Right) {
            root.go(key === Qt.Key_Left ? -1 : 1, 0);
        } else if (root.tabTurns && (key === Qt.Key_Tab || key === Qt.Key_Backtab)) {
            root.show(root.tabs[(root.tabAt + (key === Qt.Key_Tab ? 1 : 2)) % 3].id);
        } else if ((key === Qt.Key_Return || key === Qt.Key_Enter) && root.chosen) {
            root.source.write(root.chosen);
            root.done();
        } else {
            return;
        }
        event.accepted = true;
    }

    onLinesChanged: Qt.callLater(root.start)
    Component.onCompleted: {
        root.source.load();
        root.field.forceActiveFocus();
    }
    Component.onDestruction: root.source?.forget()
}
