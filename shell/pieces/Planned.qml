// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at modules/widgets/calendar/Widget.qml, which read its own list
// What is planned between two days, without a look. `calendar`: services.calendar. Read while `live`, and again when something changes.
// Entries with `fixed` cannot be changed here
import QtQuick

QtObject {
    id: root

    property var calendar: null
    property string from: ""
    property string to: ""
    property bool live: false

    property var own: []
    property var others: ({})
    property string trouble: ""
    readonly property var all: [...root.own, ...[].concat(...(root.calendar?.sources ?? []).map(s => root.others[s] ?? []))]
    readonly property var marked: new Set(root.all.map(e => e.date))
    readonly property string asked: root.live && root.calendar?.there && root.from !== "" ? JSON.stringify([root.from, root.to, root.calendar.sources, root.calendar.revision]) : ""

    function on(day: string): var {
        return root.all.filter(e => e.date === day).sort((a, b) => a.time.localeCompare(b.time));
    }

    function take(asked: string, said: var, keep: var): void {
        if (asked !== root.asked)
            return;
        if (said.ok)
            keep(said.entries);
        else
            root.trouble = said.error;
    }

    onAskedChanged: {
        const asked = root.asked;
        if (asked === "")
            return;
        root.trouble = "";
        root.calendar.read(root.from, root.to, said => root?.take(asked, said, entries => root.own = entries.map(e => Object.assign(e, { fixed: e.uid === "" }))));
        for (const place of root.calendar.sources)
            root.calendar.readOther(place, root.from, root.to, said => root?.take(asked, said, entries => root.others = Object.assign({}, root.others, { [place]: entries.map(e => Object.assign(e, { fixed: true })) })));
    }
}
