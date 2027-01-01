// SPDX-License-Identifier: GPL-3.0-or-later
// From: modules/store/Store.qml, modules/services/Services.qml, modules/task-manager/Monitor.qml, which each had it
// What the model of each program of ours has: its words, its last fault, its question, and copying.
// asking: { title, body, accept, option, chosen, risky }; a face draws it and calls chooseOption() and answer().
// What comes while one stands waits in `behind`; a yes within `readingTime` ms is not taken
import QtQuick
import Quickshell

Scope {
    id: root

    property string error: ""
    property var asking: null
    property var behind: []
    property int readingTime: 500

    signal copied(what: string)

    function tr(text: string): string {
        return text;
    }

    function copy(text: string): void {
        Quickshell.clipboardText = text;
        root.copied(text);
    }

    function ask(title: string, body: string, accept: string, yes: var, option = "", risky = false, acceptIfChosen = ""): void {
        root.lineUp("asking", title, { title: title, body: body, accept: accept, accepts: [accept, acceptIfChosen || accept], yes: yes, option: option, chosen: false, risky: risky });
    }

    function lineUp(place: string, key: string, what: var): void {
        if (!root[place])
            root[place] = Object.assign({ shownAt: Date.now(), key: key }, what);
        else if (root[place].key !== key && !root.behind.some(b => b.place === place && b.key === key))
            root.behind = [...root.behind, { place: place, key: key, what: what }];
    }

    function askNext(): void {
        const all = root.behind;
        root.behind = [];
        all.forEach(b => root.lineUp(b.place, b.key, b.what));
    }

    function unread(shown: var): bool {
        return Boolean(shown) && Date.now() - shown.shownAt < root.readingTime;
    }

    function chooseOption(on: bool): void {
        if (root.asking)
            root.asking = Object.assign({}, root.asking, { chosen: on, accept: root.asking.accepts[on ? 1 : 0] });
    }

    function answer(yes: bool): void {
        const asked = root.asking;
        if (yes && root.unread(asked))
            return;
        root.asking = null;
        if (yes && asked)
            asked.yes(asked.chosen);
        Qt.callLater(root.askNext);
    }
}
