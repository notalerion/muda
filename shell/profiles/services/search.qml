// SPDX-License-Identifier: GPL-3.0-or-later
// Files by name and by what is written in them, for Start. The work is done by plugins/muda-find, which runs only
// between begin() and end(): it holds the names in memory, so nothing is indexed on disk and nothing runs at rest.
// Belongs to the module filetools: switched off there, or not built, `available` is false and nothing else changes.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia

Scope {
    id: root

    property bool built: false
    property bool wanted: false
    // Look into files too, not only at names
    property bool inside: true
    readonly property bool available: root.built && root.wanted

    readonly property var kinds: ["", "document", "picture", "film", "sound", "folder", "archive", "code"]
    readonly property var kindNames: ["All kinds", "Documents", "Pictures", "Videos", "Music", "Folders", "Archives", "Code"]
    // In days
    readonly property var ages: [0, 1, 7, 31, 365]
    readonly property var ageNames: ["Any time", "Today", "This week", "This month", "This year"]
    property string kind: ""
    property int since: 0

    property string words: ""
    // { path, name, folder, kind, dir, size, time, line }; line: the words around the hit, for texts only
    property var names: []
    property var texts: []
    property bool busy: false

    // The answer of reckon(): sums, units and currencies. Nothing of the calculator is loaded before the first question
    property bool reckons: false
    readonly property string sum: root.reckons ? Qalculator.rawResult : ""

    function reckon(words: string): void {
        root.reckons = words.trim() !== "";
        if (root.reckons)
            Qalculator.evalAsync(words.trim());
    }

    // What people type for a unit, and its name in the calculator. Another word makes no sum: to that every word is one
    readonly property var units: {
        const names = { "$": "USD", "€": "EUR", "£": "GBP", "¥": "JPY", f: "°F", "°f": "°F", c: "°C", "°c": "°C", k: "K", kb: "kB", l: "L", ml: "mL", kmh: "km/h", lbs: "lb", w: "W", kw: "kW", kwh: "kWh", j: "J", kj: "kJ",
            m2: "m^2", m3: "m^3", km2: "km^2", cm2: "cm^2", ft2: "ft^2" };
        for (const name of ["mm", "cm", "m", "km", "in", "inch", "inches", "ft", "feet", "yd", "mi", "mile", "miles", "mg", "g", "kg", "oz", "lb", "gal", "cal", "kcal", "hp", "km/h", "m/s", "mph",
            "s", "min", "h", "second", "seconds", "minute", "minutes", "hour", "hours", "day", "days", "week", "weeks", "month", "months", "year", "years"])
            names[name] = name;
        for (const name of ["mb", "gb", "tb", "eur", "usd", "gbp", "jpy", "chf", "brl", "cny", "inr", "cad", "aud", "nzd", "mxn", "sek", "nok", "dkk", "pln", "czk", "huf", "ron", "try", "zar", "krw", "sgd", "hkd"])
            names[name] = name.toUpperCase();
        for (const name of ["kib", "mib", "gib", "tib"])
            names[name] = `${name[0].toUpperCase()}iB`;
        return names;
    }
    readonly property string unit: "(?:km/h|m/s|[a-z]{1,7}[23]?|°[cf]|[$€£¥])"
    readonly property string number: `[-(]*[$€£¥]?\\d[\\d.,]*\\s*${root.unit}?[)%!]*`
    readonly property var sumLike: new RegExp(`^${root.number}(\\s*[-+*/×÷^]\\s*${root.number})+$`)
    readonly property var turnLike: new RegExp(`^(-?[$€£¥]?\\d[\\d.,]*\\s*${root.unit}?)\\s+(?:to|in|en|a|em|para|->)\\s+(${root.unit})$`)
    readonly property var dateLike: /^\d{4}-\d{1,2}(-\d{1,2})?$|^\d{1,2}[-/]\d{1,2}[-/]\d{2,4}$/

    // What the calculator is asked for these words, "" when they are no sum and no unit to turn into another
    function asSum(words: string): string {
        const text = words.trim().toLowerCase();
        const turn = root.turnLike.exec(text);
        if (!turn && (!root.sumLike.test(text) || root.dateLike.test(text)))
            return "";
        const parts = turn ? turn.slice(1) : [text];
        const each = new RegExp(root.unit, "g");
        const used = parts.map(part => part.match(each) ?? []);
        if ([].concat(...used).some(name => !root.units[name]) || turn && used[0].length !== 1)
            return "";
        return parts.map(part => part.replace(each, name => ` ${root.units[name]} `)).join(" to ");
    }

    // A sum typed among other searches: the answer comes in when it is there, the one before stays until then
    property string asked: ""
    property string answer: ""
    property bool copies: false

    function wonder(words: string): void {
        root.asked = root.asSum(words);
        if (root.asked === "")
            root.answer = "";
        else
            Qalculator.evalAsync(root.asked);
    }

    // Also right when it is asked for before the answer is there
    function copyAnswer(): void {
        root.copies = true;
        if (!Qalculator.busy)
            root.settle();
    }

    function settle(): void {
        const said = Qalculator.result;
        const at = said.lastIndexOf(" = ");
        const value = at < 0 || /aborted|\(/.test(said.slice(at)) ? "" : said.slice(at + 3);
        root.answer = root.asked === "" ? "" : value;
        if (root.copies && value !== "")
            Quickshell.execDetached(["wl-copy", "--", value]);
        root.copies = false;
    }

    Connections {
        target: root.asked !== "" || root.copies ? Qalculator : null

        function onBusyChanged(): void {
            if (!Qalculator.busy)
                root.settle();
        }
    }

    // The day of the exchange rates behind an answer about money, "" for any other
    function ratesOf(words: string): string {
        const named = words.toLowerCase().match(/[a-z]+|[$€£¥]/g) ?? [];
        if (!named.some(name => /^[A-Z]{3}$/.test(root.units[name] ?? "")))
            return "";
        const day = Qalculator.ratesDate;
        return isNaN(day) ? "" : Qt.locale().toString(day, "d MMMM yyyy");
    }

    property int lastId: 0
    property int nameId: 0
    property int textId: 0
    property int users: 0

    readonly property string program: `${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/../build/plugins/muda-find`
    readonly property string home: Quickshell.env("HOME")

    // One call for each panel that opens, end() when it closes
    function begin(): void {
        root.users++;
    }

    function end(): void {
        root.users = Math.max(0, root.users - 1);
        if (root.users === 0) {
            root.kind = "";
            root.since = 0;
            root.ask("");
        }
    }

    function ask(words: string): void {
        words = words.trim();
        if (words === root.words)
            return;
        root.words = words;
        root.again();
    }

    function again(): void {
        root.textId = 0;
        if (root.words.length < 2) {
            root.names = [];
            root.texts = [];
            root.busy = false;
            later.stop();
            root.send(false); // ends a search that still runs
            return;
        }
        root.nameId = root.send(false);
        if (root.inside && root.words.length >= 3 && !["folder", "picture", "film", "sound", "archive"].includes(root.kind)) {
            root.busy = true;
            later.restart();
        } else {
            root.busy = false;
            root.texts = [];
            later.stop();
        }
    }

    function send(inside: bool): int {
        const id = ++root.lastId;
        if (finder.running)
            finder.write(JSON.stringify({ id, q: root.words, kind: root.kind, since: root.since, inside, limit: 60 }) + "\n");
        return id;
    }

    function open(hit: var): void {
        Quickshell.execDetached([`${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/files/open`, hit.path]);
    }

    // The folder, with the file selected
    function show(hit: var): void {
        Quickshell.execDetached([`${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/files/open`, "--select", hit.path]);
    }

    function place(hit: var): string {
        const folder = String(hit?.folder ?? "");
        return folder === root.home ? "~" : folder.startsWith(`${root.home}/`) ? `~${folder.slice(root.home.length)}` : folder;
    }

    // Names of icons, best first
    function icons(hit: var): var {
        const ending = String(hit?.name ?? "").split(".").pop().toLowerCase();
        const exact = {
            pdf: "application-pdf",
            docx: "application-vnd.openxmlformats-officedocument.wordprocessingml.document",
            xlsx: "application-vnd.openxmlformats-officedocument.spreadsheetml.sheet",
            pptx: "application-vnd.openxmlformats-officedocument.presentationml.presentation",
            odt: "application-vnd.oasis.opendocument.text",
            ods: "application-vnd.oasis.opendocument.spreadsheet",
            odp: "application-vnd.oasis.opendocument.presentation",
            epub: "application-epub+zip"
        }[ending];
        const group = {
            docx: "x-office-document", doc: "x-office-document", odt: "x-office-document", rtf: "x-office-document",
            xlsx: "x-office-spreadsheet", xls: "x-office-spreadsheet", ods: "x-office-spreadsheet", csv: "x-office-spreadsheet",
            pptx: "x-office-presentation", ppt: "x-office-presentation", odp: "x-office-presentation"
        }[ending];
        const kind = {
            folder: "folder", picture: "image-x-generic", film: "video-x-generic", sound: "audio-x-generic",
            archive: "package-x-generic", code: "text-x-script"
        }[hit?.kind];
        return [exact, group, kind, "text-x-generic"].filter(n => n);
    }

    onKindChanged: root.again()
    onSinceChanged: root.again()

    Timer {
        id: later

        interval: 300
        onTriggered: root.textId = root.send(true)
    }

    Process {
        id: finder

        running: root.users > 0 && root.available
        command: [root.program, "serve", root.home]
        stdinEnabled: true
        onStarted: if (root.words !== "") root.again()
        onExited: root.busy = false // qmllint disable signal-handler-parameters
        stdout: SplitParser {
            onRead: line => {
                let answer;
                try {
                    answer = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (answer.id === root.nameId) {
                    root.names = answer.hits;
                    root.texts = [];
                } else if (answer.id === root.textId) {
                    if (answer.hits.length > 0)
                        root.texts = [...root.texts, ...answer.hits];
                    if (answer.done)
                        root.busy = false;
                }
            }
        }
    }

    Process {
        running: true
        command: ["test", "-x", root.program]
        onExited: code => root.built = code === 0 // qmllint disable signal-handler-parameters
    }

    FileView {
        id: modules

        path: `${Quickshell.env("MUDA_USER_DIR") || (Quickshell.env("XDG_CONFIG_HOME") || root.home + "/.config") + "/muda"}/modules.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let state = {};
            try {
                state = JSON.parse(text());
            } catch (e) {}
            root.wanted = Boolean(state.enabled?.filetools);
            root.inside = state.settings?.filetools?.values?.search_inside ?? true;
        }
        onLoadFailed: root.wanted = false
    }
}
