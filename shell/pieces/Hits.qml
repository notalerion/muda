// SPDX-License-Identifier: GPL-3.0-or-later
// From: slots/launcher/windows/SearchPageContent.qml, nothing/LauncherPanel.qml and shell/modules/launcher/AppList.qml, which each asked and sorted by themselves
// What a launcher finds for the words typed: rows { key, group, near, id, name, note, run } and, by group, about, entry, page, icon, file.
// order names the groups (sum, apps, power, settings, files, inside) and how near a program is (named, closed, like, far), first to last; most: how many of one
import QtQuick

QtObject {
    id: root

    required property var services
    property string typed: ""
    property bool shown: false
    property var order: ["sum", "apps", "power", "settings", "files", "inside"]
    property var most: ({})

    readonly property string words: root.typed.trim()
    readonly property var search: root.services?.search ?? null
    readonly property var finder: root.search?.available ? root.search : null
    readonly property string asked: root.search ? root.words : ""
    readonly property bool finding: root.asked !== "" && root.shown

    readonly property var sum: {
        const answer = root.words === "" ? "" : root.search?.answer ?? "";
        if (answer === "")
            return [];
        const day = root.search.ratesOf(root.words);
        const about = day === "" ? root.words : root.tr("Rates of %1").arg(day);
        return [{ key: "sum", group: "sum", id: "sum", name: answer, about: about, note: root.tr("%1 · Enter copies the answer").arg(about), run: () => root.search.copyAnswer() }];
    }

    readonly property var programs: {
        const apps = root.services?.apps;
        if (!apps || root.words === "")
            return [];
        const found = apps.search(root.words);
        const open = found.filter(e => e.role !== "closed");
        const named = new Set(Find.find(open, root.words, e => e.name));
        const like = new Set(Find.find(open.filter(e => !named.has(e)), root.words, e => `${e.genericName} ${e.id}`));
        return found.map(e => ({
            key: `apps:${e.id}`,
            group: "apps",
            near: e.role === "closed" ? "closed" : named.has(e) ? "named" : like.has(e) ? "like" : "far",
            id: e.id,
            name: e.name,
            note: e.role === "closed" ? e.comment : root.services.twice.wordOf(e.id),
            entry: e,
            run: () => apps.launch(e.id)
        }));
    }

    readonly property var power: (root.services?.session?.findOtherSystems(root.words) ?? []).map(o => ({
        key: `power:${o.system}`, group: "power", id: o.system, name: o.text, note: root.tr("This once, then the usual start again"), run: o.run
    }))

    readonly property var settings: (root.services?.pages?.search(root.words) ?? []).map(p => ({
        key: `settings:${p.page}`, group: "settings", id: p.id, name: p.name, note: "", page: p.page, icon: p.icon, run: () => root.services.session.openSettings(p.page)
    }))

    readonly property var files: root.filesOf("files", root.finder?.names)
    readonly property var inside: root.filesOf("inside", root.finder?.texts)

    readonly property var groups: ({
        sum: root.sum, apps: root.programs, power: root.power, settings: root.settings, files: root.files, inside: root.inside,
        named: root.nearest("named"), closed: root.nearest("closed"), like: root.nearest("like"), far: root.nearest("far")
    })
    readonly property var rows: [].concat(...root.order.map(name => root.groups[name].slice(0, root.most[name])))

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    function nearest(how: string): var {
        return root.programs.filter(r => r.near === how);
    }

    function filesOf(group: string, list: var): var {
        return root.words === "" ? [] : Array.from(list ?? []).map(f => ({
            key: `${group}:${f.path}:${f.line ?? ""}`, group: group, id: f.path, name: f.name, note: String(f.line || root.finder.place(f) || ""), file: f, run: () => root.finder.open(f)
        }));
    }

    function pictureOf(row: var): string {
        return row.file ? root.services.apps.iconForAny(root.search.icons(row.file)) : ["apps", "settings"].includes(row.group) ? root.services.apps.iconFor(row.id) : "";
    }

    onAskedChanged: {
        root.search?.ask(root.asked);
        root.search?.wonder(root.asked);
    }
    onFindingChanged: root.finding ? root.search?.begin() : root.search?.end()
    Component.onDestruction: if (root.finding) root.search?.end()
}
