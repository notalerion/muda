// SPDX-License-Identifier: GPL-3.0-or-later
// Everything the window of the store knows and does, for all styles. Draws nothing. It talks to
// `muda-store serve` as PROTOCOL.md says; a face reads the properties below and calls the functions.
pragma ComponentBehavior: Bound

import QtCore
import QtQuick
import Quickshell
import Quickshell.Io
import "kit"

Scope {
    id: root

    // --- State ---
    property bool ready: false              // the engine answered
    property bool reading: false            // it still reads the lists: what is shown may not be all yet
    property string error: ""               // the last thing that went wrong, one sentence
    property string errorDetail: ""         // what the program said, only for "Show details"
    property bool tooOld: false             // the system wants its updates before anything is installed
    property var sources: ({ system: true, flathub: true, aur: false })
    property var appById: ({})              // id -> { id, name, summary, icon (url or ""), state, source, verified, kind }

    // --- Where we are: home | kind | search | app | library | downloads | mine ---
    property string page: "home"
    property string kind: ""                // id of the open row of home
    property string query: ""               // what is in the search field
    property string appId: ""
    property var trail: []                  // the places before this one
    readonly property bool canBack: root.trail.length > 0

    // --- Home and lists ---
    property var heroes: []                 // [{ id, line, picture: { key, index } }], the first is today's
    readonly property var hero: root.heroes[0] ?? null
    property var rows: []                   // [{ id, title, ids }]
    readonly property var kinds: root.rows.map(r => ({ id: r.id, name: r.title }))
    property var shown: []                  // ids of the open search or row
    property int total: 0                   // how many there are; more() brings the next
    property bool searching: false
    property bool askedAur: false           // the shown list also has programs made by other users
    readonly property bool looking: root.searching || root.reading || !root.ready
    readonly property bool offersAur: root.page === "search" && root.sources.aur === true && !root.askedAur && root.query.trim() !== "" && !root.searching

    // --- What stands in the window, the same in each style ---
    readonly property var places: [
        { id: "home", name: root.tr("Home"), count: 0 }, { id: "library", name: root.tr("Library"), count: root.updatesCount },
        { id: "downloads", name: root.tr("Downloads"), count: root.busyCount }, { id: "mine", name: root.tr("My apps"), count: 0 }
    ]
    readonly property string title: root.page === "kind" ? root.kindName(root.kind) : root.page === "search" ? root.tr("Results for “%1”").arg(root.query.trim())
        : root.page === "app" ? root.appById[root.appId]?.name ?? "" : root.places.find(p => p.id === root.page)?.name ?? ""
    readonly property bool loading: root.reading || root.error === "" && (root.page === "app" && root.app?.full !== true || root.page === "library" && !root.libraryReady || root.page === "mine" && !root.mineReady)

    // The rows of library, downloads and mine; row(id) says what stands in one
    property string order: "name"           // of the library: name | at | size
    property bool onlyUpdates: false
    readonly property var listed: root.page === "downloads" ? root.jobs.map(j => j.id) : root.page === "mine" ? root.mine.map(e => e.id) : root.page === "library" ? root.sorted(root.onlyUpdates ? root.updates : root.installed).map(a => a.id) : []

    // "" while it is not known yet
    readonly property string emptyText: {
        if (root.page === "downloads")
            return root.tr("Nothing is being installed");
        if (root.page === "library")
            return !root.libraryReady ? "" : root.onlyUpdates ? root.tr("Everything is up to date") : root.tr("No programs yet");
        if (root.page === "mine")
            return !root.mineReady || root.mineAlone.length ? "" : root.tr("The list is empty");
        if (root.looking)
            return root.reading ? root.tr("Reading the lists of programs") : root.tr("Searching");
        return root.query ? root.tr("No program is called “%1”").arg(root.query) : root.tr("There is nothing here yet");
    }

    // What one can do with the whole page: the ids for its buttons, each with deed(id) and doDeed(id)
    readonly property var deeds: root.page === "library" && root.updatesCount > 0 ? ["update"] : root.page === "downloads" && root.jobs.length > root.busyCount ? ["clear"]
        : root.page !== "mine" ? [] : root.mineFile ? ["here", "install"] : ["open", "save"]

    function deed(id: string): var {
        const main = ["update", "install", "save"].includes(id);
        return {
            text: ({ update: root.tr("Update all"), clear: root.tr("Clear the list"), here: root.tr("This computer"), install: root.tr("Install %1").arg(root.pickedCount), open: root.tr("Open a list..."), save: root.tr("Save the list...") })[id] ?? "",
            main: main,
            enabled: id === "update" ? !root.allUpdate && !root.asked["*"] : !main || root.pickedCount > 0
        };
    }

    function doDeed(id: string): void {
        if (id === "update")
            root.updateAll();
        else if (id === "clear")
            root.clearJobs();
        else if (id === "here")
            root.loadMine();
        else if (id === "install")
            root.installPicked();
        else if (id === "open")
            root.openList();
        else if (id === "save")
            root.saveList();
    }

    function sorted(list: var): var {
        return root.order === "name" ? list : list.slice().sort((a, b) => root.order === "at" ? b.at - a.at : b.size - a.size);
    }

    // { app, icon, title, under, wrong, working, done, part: 0 to 1 or -1, usable, dim, picked, way: "" | cancel | again, detail }
    function row(id: var): var {
        const out = { app: "", icon: "", title: "", under: "", wrong: false, working: false, done: false, part: -1, usable: true, dim: false, picked: false, way: "", detail: "" };
        if (root.page === "downloads") {
            const j = root.jobs.find(x => x.id === id);
            return !j ? out : Object.assign(out, {
                app: j.app, icon: j.icon, title: j.name, under: j.text, wrong: j.state === "failed", working: j.state === "working", done: j.state === "done", part: j.progress, usable: Boolean(j.app),
                way: root.isActive(j) ? j.cancel ? "cancel" : "" : j.state === "failed" || j.state === "cancelled" ? "again" : "", detail: j.state === "failed" ? j.detail ?? "" : ""
            });
        }
        if (root.page === "mine") {
            const e = root.mine.find(x => x.id === id);
            const source = e?.source === "other" ? root.tr("Put there by hand: only its name is written down") : root.sourceName(e?.source ?? "");
            const state = e?.state === "missing" ? root.tr("No longer offered") : root.mineFile && e?.state === "installed" ? root.tr("Already here") : "";
            return !e ? out : Object.assign(out, { icon: e.icon, title: e.name, under: [source, state].filter(Boolean).join(", "), usable: e.usable, dim: !e.usable, picked: e.picked });
        }
        const card = root.appById[id], own = root.installedById[id];
        return Object.assign(out, { app: id, icon: card?.icon ?? "", title: card?.name ?? id, under: card?.summary || [own?.version, root.sizeText(own?.size ?? 0)].filter(Boolean).join(", ") });
    }

    // A press on a row, and on the button for its work
    function useRow(id: var): void {
        const row = root.row(id);
        if (root.page === "mine")
            root.pick(id, !row.picked);
        else if (row.app)
            root.visit("app", row.app);
    }

    function pressWay(id: var): void {
        const way = root.row(id).way;
        if (way === "cancel")
            root.cancel(id);
        else if (way === "again")
            root.again(root.jobs.find(j => j.id === id));
    }

    // A key for the window. find: goes into the search, typed: begins it with a letter
    function key(event: var, find: var, typed: var): bool {
        const ctrl = event.modifiers & Qt.ControlModifier, alt = event.modifiers & Qt.AltModifier;
        if (ctrl && (event.key === Qt.Key_F || event.key === Qt.Key_E) || event.key === Qt.Key_F3)
            find();
        else if ((event.key === Qt.Key_Escape || event.key === Qt.Key_Back || alt && event.key === Qt.Key_Left) && root.canBack)
            root.back();
        else if (event.key === Qt.Key_F5)
            root.refresh();
        else if (!ctrl && !alt && !(event.modifiers & Qt.MetaModifier) && /[^\s\x00-\x1f\x7f-\x9f]/.test(event.text))
            typed(event.text);
        else
            return false;
        return true;
    }

    // --- Page of a program ---
    property var app: null                  // card and details together; `full` is true when the details are there
    property var pictures: ({})             // "id/index/size" -> url, "" while loading, "none" when there is none
    property var script: null               // build file from the AUR to look at: { id, verb, name, files, notes, first, seen }

    // --- Work ---
    property var jobs: []                   // [{ id: number, app, name, icon, verb, state, progress, text, error, detail, cancel }], newest first
    property var jobByApp: ({})             // id of a program -> its job that is not finished
    property var asked: ({})                // id of a program -> true between the click and the job
    readonly property int busyCount: root.jobs.filter(j => root.isActive(j)).length
    readonly property var allUpdate: root.jobs.find(j => j.verb === "updateAll" && root.isActive(j)) ?? null
    property var installed: []              // [{ id, version, newVersion, size, at, open, keep }]
    readonly property var installedById: root.installed.reduce((all, a) => Object.assign(all, { [a.id]: a }), {})
    property bool libraryReady: false
    readonly property var updates: root.installed.filter(a => root.appById[a.id]?.state === "update")
    property int systemUpdates: 0           // what the engine counts, also parts that are no program
    readonly property int updatesCount: Math.max(root.updates.length, root.systemUpdates)

    // --- My apps ---
    property var mine: []                   // [{ id, name, icon, source, state, picked, usable }]
    property string mineFile: ""            // "" this computer, else the file that was opened
    property bool mineReady: false
    // Of an opened list, from the AUR: { id, name, icon }. Never ticked, because the build file of each has to be seen first
    property var mineAlone: []
    readonly property string aloneText: root.tr("Made by other users: one at a time")
    readonly property int pickedCount: root.mine.filter(e => e.picked && e.usable).length

    property var asking: null               // { title, body, accept, option, chosen, risky }: answer(true or false)
    property var files: null                // kit/Files.qml, given by shell.qml

    signal copied(what: string)
    signal said(what: string)               // something is done, for a short note

    // All words pass here, so tools/words finds them
    function tr(text: string): string {
        return text;
    }

    // Sentences of the engine, so that the catalog has them: PROTOCOL.md, "Faults", and the titles of home
    readonly property var engineWords: [
        root.tr("There is no connection."), root.tr("Update first: the lists of the system are too old."), root.tr("Another program is installing something. It goes on when that is done."),
        root.tr("Nothing was changed: the password was not given."), root.tr("This computer does not let you install programs."), root.tr("There is not enough room on the disk."),
        root.tr("It cannot be together with another program that is installed."), root.tr("Files of another program are in its place."), root.tr("The signature of the download is not right, so it was not installed."),
        root.tr("The download failed."), root.tr("It could not be built on this computer."), root.tr("Its build file changed. Look at it again."), root.tr("Look at its build file first."),
        root.tr("The system or Muda needs it, so it stays."), root.tr("This program is no longer offered."), root.tr("A part that is needed for this is not installed."), root.tr("There already is a file with this name."), root.tr("Other programs need it, so it stays."),
        root.tr("It was put there by hand, so the store does not know its files."),
        root.tr("The battery is too low. Plug it in first."), root.tr("There is news to read first, in Settings, Updates."),
        root.tr("This file cannot be read."), root.tr("This is already being done."), root.tr("It did not work."),
        root.tr("Talk"), root.tr("Create"), root.tr("Work"), root.tr("Code"), root.tr("Listen and watch"), root.tr("Tools")
    ]

    // --- Words ---

    function kindName(id: string): string {
        return root.rows.find(r => r.id === id)?.title ?? "";
    }

    function sizeText(bytes: real): string {
        for (const [unit, step] of [["GB", 1e9], ["MB", 1e6]]) {
            if (bytes >= step)
                return `${(bytes / step).toFixed(unit === "GB" ? 1 : 0)} ${unit}`;
        }
        return bytes > 0 ? `${Math.ceil(bytes / 1000)} KB` : "";
    }

    function dateText(seconds: real): string {
        return seconds > 0 ? new Date(seconds * 1000).toLocaleDateString(Qt.locale(), Locale.ShortFormat) : "";
    }

    function sourceText(id: string): string {
        return root.sourceName(root.appById[id]?.source ?? "");
    }

    function sourceName(source: string): string {
        return ({ system: root.tr("Your system"), flathub: "Flathub", aur: root.tr("Made by other users"), other: root.tr("Put there by hand") })[source] ?? "";
    }

    // Under the name of a program from the AUR, always
    readonly property string aurWarning: root.tr("Made by other users, nobody checks it.")

    function jobText(j: var): string {
        if (j.state === "waiting")
            return root.tr("Waiting");
        if (j.state === "failed")
            return j.error || root.tr("It did not work.");
        if (j.state === "cancelled")
            return root.tr("Cancelled");
        if (j.state === "done")
            return ({ remove: root.tr("Removed"), update: root.tr("Updated"), updateAll: root.tr("Updated") })[j.verb] ?? root.tr("Installed");
        const words = {
            password: root.tr("Waiting for your password"), lock: root.tr("Waiting for another program that installs"), build: root.tr("Building"),
            install: root.tr("Installing"), remove: root.tr("Removing"), finish: root.tr("Almost done")
        };
        if (j.phase === "download")
            return j.total > 0 ? root.tr("Downloading %1 of %2").arg(root.sizeText(j.done) || "0 MB").arg(root.sizeText(j.total)) : root.tr("Downloading");
        return words[j.phase] ?? root.tr("Working");
    }

    // What the button of a program says and does. still: a press does nothing now
    // state: get | open | installed (cannot be opened) | update | waiting | working | removing
    function actionOf(id: string): var {
        const j = root.jobByApp[id], has = root.appById[id]?.state;
        if (j)
            return { state: j.state === "waiting" ? "waiting" : j.verb === "remove" ? "removing" : "working", busy: true, still: !j.cancel, text: j.text, progress: j.progress, cancel: j.cancel };
        const state = root.asked[id] ? "waiting" : has === "update" ? "update" : has !== "installed" ? "get" : root.canOpen(id) ? "open" : "installed";
        const text = ({ waiting: root.tr("Waiting"), update: root.tr("Update"), get: root.tr("Install"), open: root.tr("Open"), installed: root.tr("Installed") })[state];
        return { state: state, busy: state === "waiting", still: state === "waiting" || state === "installed", text: text, progress: -1, cancel: false };
    }

    function canRemove(id: string): bool {
        const keep = root.installedById[id]?.keep ?? (root.app?.id === id && root.app.keep);
        return !keep && ["open", "installed", "update"].includes(root.actionOf(id).state);
    }

    // [[name, value]] of the open program; what is not known is left out
    readonly property var facts: {
        const a = root.app;
        return !a ? [] : [
            [root.tr("Size"), root.sizeText(a.size ?? 0)], [root.tr("Download"), root.sizeText(a.download ?? 0)], [root.tr("Version"), a.version ?? ""], [root.tr("Licence"), a.licence ?? ""],
            [root.tr("Updated"), root.dateText(a.released ?? 0)], [root.tr("Votes"), a.aur ? String(a.aur.votes) : ""], [root.tr("Comes from"), root.sourceName(a.source ?? "")]
        ].filter(f => f[1]);
    }

    function canOpen(id: string): bool {
        const own = root.installedById[id];
        return own ? own.open === true : root.app?.id === id && root.app.open === true || root.appById[id]?.kind === "app";
    }

    // --- Programs ---

    function cardOf(c: var): var {
        return { id: c.key, name: c.name, summary: c.summary ?? "", icon: c.state === "none" ? Pictures.icon(c.icon) : Pictures.program(c.key, c.icon), state: c.state, source: c.source, verified: c.verified === true, kind: c.kind };
    }

    // Keeps the cards and gives their ids
    function remember(cards: var): var {
        const all = Object.assign({}, root.appById);
        for (const c of cards)
            all[c.key] = root.cardOf(c);
        root.appById = all;
        return cards.map(c => c.key);
    }

    // --- Going around ---

    function here(): var {
        return { page: root.page, arg: ({ kind: root.kind, search: root.query, app: root.appId })[root.page] ?? "" };
    }

    // arg: the row for "kind", the words for "search", the id of a program for "app"
    function visit(page: string, arg: string): void {
        const now = root.here();
        if (now.page === page && now.arg === (arg ?? ""))
            return;
        root.trail = root.trail.concat([now]).slice(-50);
        root.go(page, arg ?? "");
    }

    function back(): void {
        const last = root.trail[root.trail.length - 1];
        if (!last)
            return;
        root.trail = root.trail.slice(0, -1);
        root.go(last.page, last.arg);
    }

    function go(page: string, arg: string): void {
        root.error = root.errorDetail = "";
        root.page = page;
        root.onlyUpdates = false;
        if (page !== "search" && page !== "app")
            root.query = "";
        if (page === "kind") {
            root.kind = arg;
            root.shown = root.rows.find(r => r.id === arg)?.ids ?? [];
            root.total = root.shown.length;
            root.loadKind(60);
        } else if (page === "search") {
            root.query = arg;
            root.look();
        } else if (page === "app") {
            root.appId = arg;
            root.loadApp();
        } else if (page === "library") {
            root.loadLibrary();
        } else if (page === "mine" && !root.mineReady) {
            root.loadMine();
        }
    }

    // While typing. The page of results opens with the first letter and goes away with the last
    function search(text: string): void {
        if (text === root.query && root.page === "search")
            return;
        if (text.trim() === "") {
            root.query = "";
            if (root.page === "search")
                root.canBack ? root.back() : root.go("home", "");
            return;
        }
        if (root.page !== "search") {
            root.trail = root.trail.concat([root.here()]).slice(-50);
            root.shown = [];
            root.error = root.errorDetail = "";
            root.page = "search";
        }
        root.query = text;
        root.look();
    }

    property int lookCount: 60
    property bool lookWaits: false

    // One search at a time; the words typed meanwhile are asked next
    function look(): void {
        root.lookCount = 60;
        root.askedAur = false;
        if (root.searching)
            root.lookWaits = true;
        else
            root.askSearch();
    }

    function askSearch(): void {
        const text = root.query;
        root.searching = true;
        root.lookWaits = false;
        root.request("search", { text: text, count: root.lookCount }, a => {
            root.searching = false;
            if (root.page === "search" && a.ok && a.text === root.query) {
                root.shown = root.remember(a.apps);
                root.total = a.total;
            }
            if (root.lookWaits)
                root.askSearch();
        });
    }

    // Sends the words to aur.archlinux.org: only when the user asked for it
    function searchAur(): void {
        const text = root.query;
        root.askedAur = true;
        root.searching = true;
        root.request("searchAur", { text: text }, a => {
            root.searching = false;
            if (root.lookWaits)
                root.askSearch();
            else if (!a.ok) {
                root.askedAur = false;
                root.fault(a);
            } else if (root.page === "search" && text === root.query) {
                const found = root.remember(a.apps).filter(id => !root.shown.includes(id));
                root.shown = root.shown.concat(found);
                root.total += found.length;
            }
        });
    }

    // The next part of a long list: call it when its end comes near
    function more(): void {
        if (root.shown.length >= root.total || root.askedAur)
            return;
        if (root.page === "search" && !root.searching) {
            root.lookCount += 60;
            root.askSearch();
        } else if (root.page === "kind") {
            root.loadKind(root.shown.length + 60);
        }
    }

    property string kindAsked: ""

    function loadKind(count: int): void {
        const kind = root.kind, asked = `${kind}/${count}`;
        if (root.kindAsked === asked)
            return;
        root.kindAsked = asked;
        root.request("row", { row: kind, from: 0, count: count }, a => {
            if (root.kindAsked === asked)
                root.kindAsked = "";
            if (root.page !== "kind" || root.kind !== kind)
                return;
            if (!a.ok)
                return root.fault(a);
            root.shown = root.remember(a.apps);
            root.total = a.total;
        });
    }

    function loadHome(): void {
        root.request("home", {}, a => {
            if (!a.ok)
                return root.fault(a);
            root.remember(a.hero.map(h => h.card).concat(...a.rows.map(r => r.apps)));
            root.heroes = a.hero.map(h => ({ id: h.card.key, line: h.line, picture: h.picture }));
            root.rows = a.rows.map(r => ({ id: r.id, title: root.tr(r.title), ids: r.apps.map(c => c.key) }));
        });
    }

    function loadApp(): void {
        const id = root.appId;
        if (root.app?.id !== id)
            root.app = root.appById[id] ? Object.assign({ full: false }, root.appById[id]) : null;
        root.request("app", { key: id }, a => {
            if (root.appId !== id)
                return;
            if (!a.ok)
                return root.fault(a);
            root.remember([a]);
            root.app = Object.assign({}, a, root.cardOf(a), { full: true });
        });
    }

    // Loads a picture of a program; `pictures` has it later under the same name
    function pictureName(id: string, index: int, size: string): string {
        return `${id}/${index}/${size}`;
    }

    function loadPicture(id: string, index: int, size: string): void {
        const name = root.pictureName(id, index, size);
        if (root.pictures[name] !== undefined)
            return;
        root.pictures = Object.assign({}, root.pictures, { [name]: "" });
        root.request("picture", { key: id, index: index, size: size }, a => {
            const url = a.ok && a.path ? Pictures.icon(a.path) : "none";
            root.pictures = Object.assign({}, root.pictures, { [name]: url });
        });
    }

    function openHomepage(): void {
        const url = String(root.app?.homepage ?? "");
        if (/^https?:\/\//.test(url))
            Qt.openUrlExternally(url);
    }

    function copy(text: string): void {
        Quickshell.clipboardText = text;
        root.copied(text);
    }

    // --- What is installed ---

    function loadLibrary(): void {
        root.request("library", {}, a => {
            if (!a.ok)
                return root.fault(a);
            // What is gone is not installed any more, whatever list shows it
            const have = new Set(a.apps.map(c => c.key)), all = Object.assign({}, root.appById);
            for (const id in all) {
                if (all[id].state !== "none" && !have.has(id))
                    all[id] = Object.assign({}, all[id], { state: "none" });
            }
            for (const c of a.apps)
                all[c.key] = root.cardOf(c);
            root.appById = all;
            root.installed = a.apps.map(c => ({ id: c.key, version: c.version, newVersion: c.newVersion, size: c.size, at: c.at, open: c.open, keep: c.keep }));
            root.systemUpdates = a.updates;
            root.libraryReady = true;
        });
    }

    // --- Doing things ---

    // The button of a program: installs, opens or updates it, whatever it says
    function act(id: string): void {
        const now = root.actionOf(id).state;
        if (now === "get")
            root.install(id, "");
        else if (now === "open")
            root.launch(id);
        else if (now === "update")
            root.update(id);
    }

    // The same button, which cancels while something is done
    function press(id: string): void {
        const now = root.actionOf(id);
        if (!now.busy)
            root.act(id);
        else if (now.cancel)
            root.cancel(id);
    }

    function launch(id: string): void {
        root.request("open", { key: id }, a => a.ok || root.fault(a));
    }

    // Another source than the best: one of app.sources[].source
    function otherSource(source: string): void {
        if (root.app)
            root.install(root.app.id, source);
    }

    function install(id: string, source: string): void {
        if (root.asked[id] || root.jobByApp[id])
            return;
        const from = source || root.appById[id]?.source;
        const extra = source ? { source: source } : {};
        root.wait(id, true);
        if (from === "aur")
            return root.askScript(id, "install");
        root.request("plan", Object.assign({ key: id, verb: "install" }, extra), a => {
            const go = () => root.start("install", id, extra);
            if (!a.ok || a.refuse || !a.ask)
                root.wait(id, false);
            if (!a.ok)
                return root.fault(a);
            if (a.refuse)
                return root.fault({ error: a.error, text: a.refuse });
            if (!a.ask)
                return go();
            root.wait(id, false);
            const body = a.removes.length ? root.tr("These go away for it: %1").arg(a.removes.join(", ")) : root.tr("It needs %1 more on the disk.").arg(root.sizeText(a.size) || "0 MB");
            root.ask(root.tr("Install %1?").arg(root.appById[id]?.name ?? id), body, root.tr("Install"), go);
        });
    }

    function askScript(id: string, verb: string): void {
        root.wait(id, true);
        root.request("script", { key: id }, a => {
            root.wait(id, false);
            if (!a.ok)
                return root.fault(a);
            const name = root.appById[id]?.name ?? id, again = verb === "update";
            root.script = {
                id: id, verb: verb, name: name, title: (again ? root.tr("Update %1?") : root.tr("Install %1?")).arg(name), accept: again ? root.tr("Update") : root.tr("Install"),
                files: a.files, notes: a.notes, first: a.first, seen: a.seen
            };
        });
    }

    function scriptAbout(file: var): string {
        return root.script?.first ? root.tr("What will be run on this computer") : file?.diff ? root.tr("What changed since last time") : root.tr("Nothing changed since last time");
    }

    // The build file was looked at: true builds it
    function answerScript(yes: bool): void {
        const s = root.script;
        root.script = null;
        if (yes && s)
            root.start(s.verb, s.id, s.verb === "install" ? { source: "aur", seen: s.seen } : { seen: s.seen });
    }

    function update(id: string): void {
        if (root.appById[id]?.source === "system")
            root.ask(root.tr("Update everything?"), root.tr("The programs of the system are updated together, so that they keep fitting each other."), root.tr("Update all"), () => root.updateAll());
        else if (root.appById[id]?.source === "aur")
            root.askScript(id, "update");
        else
            root.start("update", id, {});
    }

    function updateAll(): void {
        root.start("updateAll", "", {});
    }

    function remove(id: string): void {
        root.askRemove(id, root.appById[id]?.name ?? id, []);
    }

    // along: names of other programs that are in the same package
    function askRemove(id: string, name: string, along: var): void {
        if (root.asked[id] || root.jobByApp[id])
            return;
        root.wait(id, true);
        root.request("plan", { key: id, verb: "remove" }, a => {
            root.wait(id, false);
            if (!a.ok)
                return root.fault(a);
            if (a.refuse)
                return root.fault({ error: a.error, text: a.refuse });
            const flat = root.appById[id]?.source === "flathub";
            const body = [
                along.length ? root.tr("These programs are part of it and go too: %1").arg(along.join(", ")) : "",
                a.removes.length ? root.tr("These go with it, nothing else needs them: %1").arg(a.removes.join(", ")) : "",
                flat ? "" : root.tr("Your own files stay.")
            ].filter(Boolean).join("\n");
            root.ask(root.tr("Remove %1?").arg(name), body, root.tr("Remove"), data => {
                root.start("remove", id, flat ? { data: data } : {});
                if (!root.installedById[id])
                    root.visit("downloads", "");
            }, flat ? root.tr("Also delete what it saved: settings and its own files") : "", true);
        });
    }

    property string toRemove: ""
    // Quickshell reads the menu entries only after their first use, and a moment later
    readonly property bool namesKnown: DesktopEntries.applications.values.length > 0
    readonly property bool canAskRemove: root.toRemove !== "" && root.ready && root.namesKnown

    onCanAskRemoveChanged: {
        if (root.canAskRemove)
            owner.running = true;
    }

    // entry: the id of a program in the menu
    function uninstall(entry: string): void {
        root.visit("library", "");
        root.toRemove = entry;
    }

    function removeOwned(entry: string, found: var): void {
        const nameOf = id => DesktopEntries.byId(id)?.name ?? "";
        const name = nameOf(entry) || entry;
        if (!found.key)
            return root.fault({ text: "It was put there by hand, so the store does not know its files." });
        const along = found.along.filter(id => DesktopEntries.byId(id)?.noDisplay === false).map(nameOf).filter(Boolean);
        root.request("app", { key: found.key }, a => {
            if (a.ok) {
                root.remember([a]);
                const anotherCopy = (a.source === "flathub") !== (found.source === "flathub");
                return anotherCopy ? root.visit("app", a.key) : root.askRemove(a.key, name, along);
            }
            if (found.source !== "aur")
                return root.fault(a);
            root.request("library", {}, all => {
                const same = all.ok ? all.apps.filter(c => c.name === name && !["system", "flathub"].includes(c.source)) : [];
                if (same.length !== 1)
                    return root.fault(a);
                root.remember(same);
                root.askRemove(same[0].key, name, along);
            });
        });
    }

    Process {
        id: owner

        command: [Quickshell.shellPath("owner"), root.toRemove]
        stdout: StdioCollector {
            onStreamFinished: {
                const entry = root.toRemove;
                root.toRemove = "";
                root.removeOwned(entry, JSON.parse(this.text || '{"key": "", "along": []}'));
            }
        }
    }

    function start(verb: string, id: string, extra: var): void {
        root.error = root.errorDetail = "";
        const name = id || "*";
        root.wait(name, true);
        root.request(verb, Object.assign(id ? { key: id } : {}, extra), a => {
            root.wait(name, false);
            if (!a.ok)
                root.fault(a);
        });
    }

    function wait(id: string, on: bool): void {
        const next = Object.assign({}, root.asked);
        if (on)
            next[id] = true;
        else
            delete next[id];
        root.asked = next;
    }

    // A job by its number, or the one of a program by its id
    function cancel(what: var): void {
        const job = typeof what === "number" ? what : root.jobByApp[what]?.id;
        if (job)
            root.request("cancel", { job: job }, a => a.ok || root.fault(a));
    }

    // Tries a failed job again
    function again(j: var): void {
        if (j.verb === "updateAll")
            root.updateAll();
        else if (j.verb === "remove")
            root.remove(j.app);
        else if (j.verb === "update")
            root.update(j.app);
        else
            root.install(j.app, "");
    }

    function clearJobs(): void {
        root.request("clear", {}, () => root.loadJobs());
    }

    // New lists of programs from Flathub; those of the system come with updateAll
    function refresh(): void {
        root.request("refresh", {}, a => a.ok || root.fault(a));
    }

    function isActive(j: var): bool {
        return j.state === "waiting" || j.state === "working";
    }

    function jobOf(j: var): var {
        const one = { id: j.job, app: j.key, name: j.verb === "updateAll" ? root.tr("All updates") : j.name, icon: Pictures.icon(j.icon), verb: j.verb, state: j.state, phase: j.phase,
            progress: j.progress ?? -1, done: j.done, total: j.total, cancel: j.cancel, error: j.text ? root.tr(j.text) : "", detail: j.detail, at: j.at };
        one.text = root.jobText(one);
        return one;
    }

    function setJobs(list: var): void {
        const busy = {};
        for (const j of list) {
            if (root.isActive(j) && j.app)
                busy[j.app] = j;
        }
        // Of each program only the newest, or an old failure stays beside what went well
        root.jobs = list.filter((j, i) => !j.app || root.isActive(j) || list.findIndex(x => x.app === j.app) === i);
        root.jobByApp = busy;
    }

    function loadJobs(): void {
        root.request("jobs", {}, a => {
            if (a.ok)
                root.setJobs(a.jobs.map(j => root.jobOf(j)).reverse());
        });
    }

    function takeJob(raw: var): void {
        const j = root.jobOf(raw), at = root.jobs.findIndex(x => x.id === j.id);
        const list = root.jobs.slice();
        if (at < 0)
            list.unshift(j);
        else
            list[at] = j;
        root.setJobs(list);
        if (j.state === "failed") {
            root.error = j.name && j.verb !== "updateAll" ? `${j.name}: ${j.error}` : j.error;
            root.errorDetail = j.detail;
        } else if (j.state === "done") {
            root.said(j.name ? `${j.name}: ${j.text}` : j.text);
            if (j.verb === "updateAll")
                root.tooOld = false;
        }
    }

    // --- My apps ---

    function showMine(entries: var, file: string): void {
        // Programs with a window first.
        // From this computer everything is written unless unticked; from a file only what is not here yet
        const alone = e => file !== "" && e.source === "aur" && e.state === "none";
        const rest = entries.filter(e => !alone(e));
        root.mineAlone = entries.filter(alone).map(e => ({ id: e.ref, name: e.name, icon: Pictures.icon(e.icon) }));
        root.mine = rest.filter(e => e.kind !== "package").concat(rest.filter(e => e.kind === "package")).map(e => {
            const usable = file ? e.state === "none" && e.source !== "other" : true;
            return { id: e.ref, name: e.name, icon: Pictures.icon(e.icon), source: e.source, state: e.state, kind: e.kind ?? "app", usable: usable, picked: usable };
        });
        root.mineFile = file;
        root.mineReady = true;
    }

    function loadMine(): void {
        root.request("mine", {}, a => a.ok ? root.showMine(a.entries, "") : root.fault(a));
    }

    function pick(id: string, on: bool): void {
        root.mine = root.mine.map(e => e.id === id && e.usable ? Object.assign({}, e, { picked: on }) : e);
    }

    function pickAll(on: bool): void {
        root.mine = root.mine.map(e => e.usable ? Object.assign({}, e, { picked: on }) : e);
    }

    readonly property var listFilter: [`${root.tr("List of programs")} (*.json)`]

    // Into Documents, without a dialog: the one of Qt leaves the field for the name empty and without the cursor
    function saveList(): void {
        const folder = decodeURIComponent(StandardPaths.writableLocation(StandardPaths.DocumentsLocation).toString().replace(/^file:\/\//, ""));
        root.writeList(`${folder}/muda-programs.json`, false);
    }

    function writeList(path: string, replace: bool): void {
        root.error = root.errorDetail = "";
        root.request("export", { path: path, without: root.mine.filter(e => !e.picked).map(e => e.id), replace: replace }, a => {
            if (a.ok)
                root.said(root.tr("%1 programs written to %2").arg(a.count).arg(path.split("/").slice(-2).join("/")));
            else if (a.error === "exists")
                root.ask(root.tr("Replace the file?"), root.tr("%1 is already there.").arg(path.split("/").pop()), root.tr("Replace"), () => root.writeList(path, true), "", true);
            else
                root.fault(a);
        });
    }

    function openList(): void {
        root.files.pick({ title: root.tr("Open a list of programs"), filters: root.listFilter, done: paths => root.readList(paths[0]) });
    }

    function readList(path: string): void {
        root.error = root.errorDetail = "";
        root.request("import", { path: path }, a => a.ok ? root.showMine(a.entries, path) : root.fault(a));
    }

    function installPicked(): void {
        const refs = root.mine.filter(e => e.picked && e.usable).map(e => e.id);
        if (!refs.length)
            return;
        root.request("installList", { refs: refs }, a => a.ok ? root.visit("downloads", "") : root.fault(a));
    }

    // --- Questions ---

    // yes gets whether the option was ticked
    function ask(title: string, body: string, accept: string, yes: var, option = "", risky = false): void {
        root.asking = { title: title, body: body, accept: accept, yes: yes, option: option, chosen: false, risky: risky };
    }

    function choose(on: bool): void {
        if (root.asking)
            root.asking = Object.assign({}, root.asking, { chosen: on });
    }

    function answer(yes: bool): void {
        const asked = root.asking;
        root.asking = null;
        if (yes && asked)
            asked.yes(asked.chosen);
    }

    function askClose(): void {
        if (root.busyCount)
            root.ask(root.tr("Close the store?"), root.tr("Something is still being done. It may stop half way."), root.tr("Close"), () => Qt.quit(), "", true);
        else
            Qt.quit();
    }

    readonly property bool needsRootCopy: root.error.includes("muda root-copy")

    function rootCopy(): void {
        Quickshell.execDetached([Quickshell.shellPath("../../bin/muda"), "app", "root-copy"]);
    }

    function fault(a: var): void {
        if (a.error === "stale") {
            root.tooOld = true;
            root.ask(root.tr("Update first"), root.tr("The system is older than its lists of programs. After the updates you can install again."), root.tr("Update all"), () => root.updateAll());
            return;
        }
        root.error = root.tr(a.text || "It did not work.");
        root.errorDetail = a.detail ?? "";
    }

    // --- The engine ---

    // Another program that answers the same: `python3 sample.py` shows the window with made-up programs
    property var command: Quickshell.env("MUDA_STORE_ENGINE") ? Quickshell.env("MUDA_STORE_ENGINE").split(" ") : [Quickshell.shellPath("../../build/plugins/muda-store"), "serve"]
    property int count: 0
    property var waiting: ({})              // number of a request -> what to do with its answer

    function request(what: string, more: var, done: var): void {
        if (!engine.running)
            return done({ ok: false, error: "missing", text: root.stopped });
        root.count++;
        root.waiting[root.count] = done;
        engine.write(`${JSON.stringify(Object.assign({ id: root.count, do: what }, more))}\n`);
    }

    function hear(line: string): void {
        let a = null;
        try {
            a = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (a.event === "job") {
            root.takeJob(a.job);
        } else if (a.event === "more") {
            // What takes a while: sizes, permissions, votes
            if (root.app?.id === a.key && root.app.full)
                root.app = Object.assign({}, root.app, a);
        } else if (a.event === "changed") {
            root.hello();
            if (a.what === "lists") {
                root.loadHome();
                if (root.page === "search")
                    root.look();
                else if (root.page === "kind")
                    root.loadKind(60);
            }
            root.loadLibrary();
            if (root.page === "app")
                root.loadApp();
            if (!root.mineFile)
                root.mineReady = false;
            if (root.page === "mine" && !root.mineReady)
                root.loadMine();
        } else {
            const done = root.waiting[a.id];
            delete root.waiting[a.id];
            if (done)
                done(a);
        }
    }

    function hello(): void {
        root.request("hello", { lang: Qt.locale().name }, a => {
            root.ready = true;
            root.reading = a.ok && a.ready === false;
            if (!a.ok)
                return root.fault(a);
            root.sources = a.sources;
            root.tooOld = a.stale;
            root.systemUpdates = a.updates;
        });
    }

    readonly property string stopped: root.tr("The part of the store that installs is not running.")

    function restart(): void {
        root.error = "";
        engine.running = true;
    }

    Process {
        id: engine

        property real since: 0

        running: true
        command: root.command
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => root.hear(line)
        }
        onStarted: {
            since = Date.now();
            root.hello();
            root.loadHome();
            root.loadLibrary();
            root.loadJobs();
            if (root.page !== "home")
                root.go(root.page, root.here().arg);
        }
        onRunningChanged: {
            if (running)
                return;
            // It ended by itself, or never began. One that worked for a while is started again, unless it left something half done
            const again = root.busyCount === 0 && since > 0 && Date.now() - since > 5000;
            root.ready = root.searching = root.reading = false;
            root.waiting = {};
            root.asked = {};
            root.kindAsked = "";
            root.setJobs([]);
            if (again)
                Qt.callLater(root.restart);
            else
                root.error = root.stopped;
        }
    }
}
