// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at fonts.qml for the way of a helper
// The calendar of the user, one .ics file that other programs read too (modules/widgets/entries.py), and the ones that are only read.
// Without modules/widgets there is none: `there` is false and the calendars only show the days.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import qs.pieces
import qs.utils

Scope {
    id: root

    required property var engine

    readonly property bool there: root.engine !== null
    // What is planned on a day, with its form: { calendar, engine, day, live }, closed()
    readonly property string page: root.there ? `file://${Paths.modules}/widgets/calendar/Day.qml` : ""
    readonly property string path: `${Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share"}/calendars/personal.ics`
    // One more calendar, an address or a file that is only read; the widgets may name others
    readonly property string another: root.engine?.loaded ? String(root.engine.data.calendar?.another ?? "") : ""
    property string anotherError: ""
    readonly property var sources: [...new Set([root.another, ...(root.engine?.items ?? []).filter(i => i.id === "calendar").map(i => String(i.settings?.source ?? "").trim())].filter(Boolean))]
    property int revision: 0
    property bool found: false

    // [{ at, start, date, time, title }]: reminders of the next weeks, and when to ask for more
    property var coming: []
    property real renewAt: 0
    readonly property real renewEvery: 7 * 864e5
    readonly property real triesAgainAfter: 36e5

    // { uid, before, after, words }: what Undo gives back, while the entry stands as `after` marks it
    property var last: null
    // The entry somebody is writing, { day, entry, chosen, title }: a panel that is let go meanwhile gives it to the next
    property var half: null

    readonly property var kept: root.engine?.loaded ? root.engine.data.calendar?.events ?? [] : []

    function understand(text: string, today: string): var {
        return Said.understand(text, today, Tr.locale.name.slice(0, 2), Tr.locale.dateFormat(Locale.ShortFormat).startsWith("M"));
    }

    function read(from: string, to: string, done: var): void {
        file.call(["own", from, to], done, null);
    }

    function readOther(place: string, from: string, to: string, done: var): void {
        other.call(["read"], done, null, JSON.stringify({ place, from, to }));
    }

    function setAnother(place: string): void {
        const wanted = place.trim();
        if (!root.engine?.loaded || wanted === root.another)
            return;
        root.anotherError = "";
        root.engine.save("calendar", Object.assign({}, root.engine.data.calendar, { another: wanted }));
        if (wanted === "")
            return;
        const today = Qt.formatDate(new Date(), "yyyy-MM-dd");
        root.readOther(wanted, today, today, said => {
            if (wanted === root.another)
                root.anotherError = said.ok ? "" : said.error;
        });
    }

    function renew(): void {
        root.renewAt = 0;
        if (!root.found || !root.there)
            root.coming = [];
        else
            file.call(["coming"], said => {
                if (!said.ok) {
                    root.renewAt = Date.now() + root.triesAgainAfter;
                    return;
                }
                root.coming = said.coming;
                root.renewAt = said.any ? Date.now() + root.renewEvery : 0;
            }, null);
    }

    function ask(what: string, about: var, words: string, done: var): void {
        file.call([what], said => {
            if (said.ok) {
                root.last = said.uid ? { uid: said.uid, before: said.before, after: said.after, words: `${words}: ${said.title}` } : null;
                if (!root.found)
                    disk.reload();
            }
            done?.(said);
        }, null, JSON.stringify(about));
    }

    // Only the keys that are there change; without uid it is a new one
    function write(entry: var, done: var): void {
        root.ask("write", entry, entry.uid ? Tr.tr("Changed") : Tr.tr("Added"), done);
    }

    function remove(entry: var, onlyThisDay: bool, done: var): void {
        root.ask("remove", { uid: entry.uid, rid: entry.rid, at: onlyThisDay ? entry.at : "" }, Tr.tr("Deleted"), done);
    }

    function undo(done: var): void {
        if (root.last)
            root.ask("undo", { uid: root.last.uid, before: root.last.before, after: root.last.after }, "", done);
    }

    onKeptChanged: {
        const old = root.kept;
        if (old.length === 0)
            return;
        root.ask("take", old, "", said => {
            const store = root.engine?.data.calendar;
            if (said.ok && store)
                root.engine.save("calendar", Object.assign({}, store, { events: [], moved: [...(store.moved ?? []), ...old] }));
        });
    }
    onRevisionChanged: root.renew()
    onThereChanged: root.renew()

    function tellAll(): void {
        root.revision += 1;
    }

    FileView {
        id: disk

        path: root.path
        watchChanges: root.found
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            root.found = true;
            Qt.callLater(root.tellAll);
        }
        onLoadFailed: {
            if (root.found)
                Qt.callLater(root.tellAll);
            root.found = false;
        }
    }

    HelperProcess {
        id: file

        script: `file://${Paths.modules}/widgets/entries.py`
        python: ["python3", "-B"]
        repeats: true
        limit: 20
    }

    HelperProcess {
        id: other

        script: `file://${Paths.modules}/widgets/entries.py`
        python: ["python3", "-B"]
        repeats: true
        limit: 30
    }
}
