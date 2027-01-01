// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Plasma and GNOME, neither says that a program put itself into the start
.pragma library

const most = 500;
const oursOrChosenOnOurPages = /^(muda|caelestia)[.-]/i;
const startsOthers = /^(flatpak|snap|env|sh|bash|zsh|dash|fish|python[\d.]*|perl|ruby|node|java|electron\d*|wine\d*|mono|gtk-launch|gio|xdg-open|systemd-run|setsid|nohup|nice|sleep|steam|gamemoderun|prime-run)$/;

function theirs(apps) {
    return apps.filter(app => !oursOrChosenOnOurPages.test(app.id));
}

function news(known, apps) {
    return theirs(apps).filter(app => app.on && !known.includes(app.id));
}

function remembered(known, apps) {
    return [...known, ...theirs(apps).map(app => app.id).filter(id => !known.includes(id))].slice(-most);
}

function read(text) {
    try {
        const ids = JSON.parse(text).ids;
        return Array.isArray(ids) ? ids.map(String) : null;
    } catch (e) {
        return null;
    }
}

function words(command) {
    return (String(command ?? "").match(/"[^"]*"|\S+/g) ?? []).map(word => word.replace(/^"|"$/g, "")).filter(word => !/^%[a-zA-Z]$/.test(word));
}

function program(command) {
    return (words(command)[0] ?? "").split("/").pop();
}

function whatRuns(command) {
    const [, ...rest] = words(command);
    const first = program(command);
    if (first === "flatpak" && rest[0] === "run")
        return `flatpak ${rest.slice(1).find(word => !word.startsWith("-")) ?? ""}`;
    return startsOthers.test(first) ? [first, ...rest].join(" ") : first;
}

function plain(words, length) {
    const clean = String(words ?? "").replace(/[<>&\x00-\x1f\x7f-\x9f\u200b-\u200f\u2028-\u202e\u2066-\u2069]/g, " ").trim();
    return clean.length > length ? `${clean.slice(0, length - 1)}…` : clean;
}
