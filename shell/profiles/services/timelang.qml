// SPDX-License-Identifier: GPL-3.0-or-later
// Clock, time zone and languages of the system for the settings pages: read when a page asks (load()).
// "Set the time zone by itself" is off until the user switches it on: then a new network asks ipwho.is
// where it is (the service the weather uses), nothing else is sent.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.utils

Scope {
    id: root

    // The network in use, "" without one: a new one can be a new place
    property string place: ""

    // { zone, auto, canAuto, synced, last, server, canSync }; ok: false without systemd's time service
    property var clock: ({ ok: true, zone: "", auto: false, canAuto: false, synced: false, last: 0, server: "", canSync: false })
    // [{ id, offset, text }], from west to east
    property var zones: []
    readonly property bool autoZone: kept.values.autoZone
    // Zones of the clocks the user added
    readonly property var clocks: kept.values.clocks
    // { LANG, LC_TIME... } as set for the next sign-in
    property var locale: ({})
    property var installed: []
    // Every language the system can make
    property var available: []
    property bool localeService: true
    // A language was changed since this session began
    property bool signInAgain: false
    property string error: ""
    readonly property string busy: helper.running

    readonly property bool translated: Tr.supportedLanguages.length > 0
    readonly property string chosenText: root.translated ? Tr.tr("The desktop changes at once, programs after signing in again") : Tr.tr("For programs, after signing in again. The desktop itself speaks English so far")
    readonly property string addedText: root.translated ? Tr.tr("It is set up for programs and becomes the language of the desktop") : Tr.tr("It is set up for programs. The desktop itself speaks English so far")

    readonly property string formats: root.locale.LC_TIME || root.locale.LANG || "C"
    readonly property string country: root.locale.LC_ADDRESS || root.locale.LANG || "C"

    function explain(error: string): string {
        return ({
                denied: Tr.tr("Nothing was changed: the password was not given."),
                missing: Tr.tr("The system service for this is not there (systemd)."),
                silent: Tr.tr("The time server did not answer. Is there a connection?")
            })[error] ?? error;
    }

    function load(): void {
        helper.call(["status"], said => {
            root.clock = said.ok ? said : Object.assign({}, root.clock, { ok: false });
        }, null);
        if (root.zones.length === 0)
            helper.call(["zones"], said => {
                root.error = said.ok ? root.error : root.explain(said.error);
                root.zones = (said.zones ?? []).map(z => ({ id: z.id, offset: z.offset, text: `(${root.offsetText(z.offset)}) ${root.zoneName(z.id)}` }));
            }, null);
    }

    function loadLanguages(): void {
        helper.call(["locale"], said => {
            if (!said.ok) {
                root.error = root.explain(said.error);
                return;
            }
            root.locale = said.set;
            root.installed = said.installed;
            root.available = said.available;
            root.localeService = said.service;
        }, null);
    }

    function change(args: var, done: var): void {
        root.error = "";
        helper.call(args, said => {
            root.error = said.ok ? "" : root.explain(said.error);
            done?.(said.ok);
            root.load();
        }, null);
    }

    // "America/Argentina/Buenos_Aires": the city, then where
    function zoneName(id: string): string {
        const parts = id.replace(/_/g, " ").split("/");
        const city = parts.pop();
        return parts.length > 0 ? `${city}, ${parts.reverse().join(", ")}` : city;
    }

    function offsetText(minutes: int): string {
        const m = Math.abs(minutes);
        return `UTC${minutes < 0 ? "-" : "+"}${String(Math.floor(m / 60)).padStart(2, "0")}:${String(m % 60).padStart(2, "0")}`;
    }

    // The clock on the wall in another zone
    function dateIn(zone: string, date: date): date {
        const offset = root.zones.find(z => z.id === zone)?.offset ?? 0;
        return new Date(date.getTime() + (offset + date.getTimezoneOffset()) * 60000);
    }

    function setZone(zone: string): void {
        root.change(["zone", zone], ok => {
            // Dates of this program follow only when told
            if (ok)
                Date.timeZoneUpdated();
        });
    }

    function setAuto(on: bool): void {
        root.change(["auto", on ? "on" : "off"], null);
    }

    function setTime(date: date): void {
        root.change(["time", String(date.getTime())], null);
    }

    function sync(): void {
        root.change(["sync"], null);
    }

    function setAutoZone(on: bool): void {
        kept.change({ autoZone: on });
        if (on)
            root.findZone();
    }

    function addClock(zone: string): void {
        if (!root.clocks.includes(zone))
            kept.change({ clocks: [...root.clocks, zone] });
    }

    function removeClock(zone: string): void {
        kept.change({ clocks: root.clocks.filter(c => c !== zone) });
    }

    onPlaceChanged: {
        if (root.autoZone && root.place !== "")
            asking.restart();
    }

    // A network that just came up does not answer yet
    Timer {
        id: asking

        interval: 5000
        onTriggered: root.findZone()
    }

    function findZone(): void {
        const request = new XMLHttpRequest();
        request.onreadystatechange = () => {
            if (request.readyState !== XMLHttpRequest.DONE || !root.autoZone)
                return;
            let zone = "";
            try {
                zone = String(JSON.parse(request.responseText).timezone?.id ?? "");
            } catch (e) {}
            if (!/^[A-Za-z_]+(\/[A-Za-z0-9_+-]+)+$/.test(zone)) {
                root.error = Tr.tr("The place could not be found.");
                return;
            }
            helper.call(["status"], said => {
                if (said.ok && said.zone !== zone)
                    root.setZone(zone);
            }, null);
        };
        request.open("GET", "https://ipwho.is/?fields=timezone.id");
        request.send();
    }

    // ---- Languages ----

    function languageName(id: string): string {
        const l = Qt.locale(id.split(/[.@]/)[0]);
        const name = l.name === "C" ? id : l.nativeLanguageName || id;
        const country = l.name === "C" ? "" : l.nativeTerritoryName;
        // "ca_ES@valencia" is another one than "ca_ES"
        const kind = id.split("@")[1];
        return country ? `${name.charAt(0).toUpperCase()}${name.slice(1)} (${kind ? `${country}, ${kind}` : country})` : name;
    }

    function countryName(id: string): string {
        const l = Qt.locale(id.split(/[.@]/)[0]);
        return l.name === "C" ? id : l.nativeTerritoryName || id;
    }

    function named(ids: var): var {
        return ids.map(l => ({ text: root.languageName(l), value: l })).sort((a, b) => a.text.localeCompare(b.text));
    }

    readonly property var everyId: [...new Set([...root.installed, ...root.available])]
    readonly property var readyLanguages: root.named(root.installed)
    readonly property var moreLanguages: root.named(root.available.filter(l => !root.installed.includes(l)))
    readonly property var everyFormat: root.named(root.everyId)
    // One entry for each country, in the language of the user where the country has it
    readonly property var countries: {
        const best = {};
        const mine = String(root.locale.LANG ?? "").split("_")[0];
        for (const l of root.everyId) {
            const land = l.slice(l.indexOf("_") + 1, l.indexOf("_") + 3);
            if (!best[land] || (l.split("_")[0] === mine && best[land].split("_")[0] !== mine))
                best[land] = l;
        }
        return Object.values(best).map(l => ({ text: root.countryName(l), value: l })).sort((a, b) => a.text.localeCompare(b.text));
    }

    // How the chosen format writes things: [{ text, value }]
    function samples(date: date): var {
        const form = Qt.locale(root.formats.split(/[.@]/)[0]);
        return [
            { text: Tr.tr("Short date"), value: date.toLocaleDateString(form, Locale.ShortFormat) },
            { text: Tr.tr("Long date"), value: date.toLocaleDateString(form, Locale.LongFormat) },
            { text: Tr.tr("Time"), value: date.toLocaleTimeString(form, Locale.ShortFormat) },
            { text: Tr.tr("First day of week"), value: form.standaloneDayName(form.firstDayOfWeek % 7) },
            { text: Tr.tr("Number"), value: (1234567.89).toLocaleString(form, "f", 2) },
            { text: Tr.tr("Currency"), value: (1234.5).toLocaleCurrencyString(form) }
        ];
    }

    // Programs and the desktop: the same language, else that of another country, else as the system says
    function speak(id: string): void {
        root.setLanguage(id, ok => {
            if (!ok)
                return;
            const ours = Tr.supportedLanguages;
            const bare = id.split(/[.@]/)[0];
            Tr.language = ours.find(l => l === bare) ?? ours.find(l => l.split("_")[0] === bare.split("_")[0]) ?? "";
        });
    }

    function setLocale(values: var, done: var): void {
        root.error = "";
        helper.call(["set-locale", ...Object.keys(values).map(k => `${k}=${values[k]}`)], said => {
            root.error = said.ok ? "" : root.explain(said.error);
            root.signInAgain = root.signInAgain || said.ok;
            done?.(said.ok);
            root.loadLanguages();
        }, null);
    }

    // What the words of programs follow; formats stay as they are
    function setLanguage(id: string, done: var): void {
        const kept = {};
        for (const key of ["LC_ADDRESS", "LC_IDENTIFICATION", "LC_MEASUREMENT", "LC_MONETARY", "LC_NAME", "LC_NUMERIC", "LC_PAPER", "LC_TELEPHONE", "LC_TIME"])
            kept[key] = root.locale[key] || root.locale.LANG || id;
        root.setLocale(Object.assign(kept, { LANG: id, LC_MESSAGES: "", LANGUAGE: "" }), done);
    }

    function setFormats(id: string): void {
        root.setLocale({ LC_TIME: id, LC_NUMERIC: id, LC_MONETARY: id }, null);
    }

    function setCountry(id: string): void {
        root.setLocale({ LC_ADDRESS: id, LC_TELEPHONE: id, LC_NAME: id, LC_IDENTIFICATION: id, LC_PAPER: id, LC_MEASUREMENT: id }, null);
    }

    HelperProcess {
        id: helper

        script: "timelang.py"
    }

    Kept {
        id: kept

        name: "time"
        standards: ({ autoZone: false, clocks: [] })
        onRead: {
            if (root.autoZone && root.place !== "")
                asking.restart();
        }
    }
}
