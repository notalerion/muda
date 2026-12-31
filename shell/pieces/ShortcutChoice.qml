// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the two Surface.qml of slots/shortcuts, which had this once each
// The list of shortcuts without a look: its lines, the search, and the key that is waited for.
import QtQuick
import Quickshell

QtObject {
    id: root

    required property var source
    required property bool open
    required property var tr
    property string typed: ""

    readonly property bool live: Boolean(root.source) && root.open
    readonly property bool waiting: Boolean(root.source?.waiting)
    readonly property var found: Find.find(root.source.list, root.typed, e => `${root.tr(e.text)} ${e.keys.join(" ")}`)
    readonly property var rows: [].concat(...root.source.groups.map(group => {
        const own = root.found.filter(e => e.group === group);
        return own.length === 0 ? [] : [root.heading(group), ...own.map((e, i) => root.line(e, own[i - 1]))];
    }))
    readonly property ScriptModel model: ScriptModel {
        objectProp: "id"
        values: root.rows
    }

    onLiveChanged: {
        if (root.live)
            root.source.refresh();
        else if (root.waiting)
            root.source.wait("");
    }

    Component.onDestruction: {
        if (root.waiting)
            root.source.wait("");
    }

    function heading(group: string): var {
        return { id: group, heading: true, text: root.tr(group), keys: [], note: "", asks: "", more: false, changed: false };
    }

    function line(entry: var, before: var): var {
        const waits = entry.id === root.source.waiting;
        const twin = waits ? root.source.wantedBy : entry.twin;
        const more = before?.text === entry.text;
        return {
            id: entry.id,
            heading: false,
            more: more,
            text: more ? root.tr("or") : root.tr(entry.text),
            keys: waits ? [] : entry.keys.length > 0 ? entry.keys : ["–"],
            note: twin === "" ? "" : root.tr("Also on this key: %1").replace("%1", twin === "?" ? root.tr("another program") : twin.split(", ").map(t => root.tr(t)).join(", ")),
            asks: !waits ? "" : root.source.wanted === "" ? root.tr("Press the new keys") : root.tr("Press them again to use them for both"),
            changed: entry.changed
        };
    }

    function press(event: var): void {
        if (!root.waiting)
            return;
        root.source.pressed(event);
        event.accepted = true;
    }

    function choose(id: string): void {
        root.source.wait(id === root.source.waiting ? "" : id);
    }
}
