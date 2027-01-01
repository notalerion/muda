// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Plasma (one [Services] entry for each desktop-entry) and GNOME (application-id); neither tells the pages of a browser apart
.pragma library

const standard = { on: true, sound: true, lock: true, through: false };

const most = 60;

// Firefox does not say which page speaks; Chromium puts the address first, as a link until version 159 at least:
// https://github.com/chromium/chromium/blob/main/chrome/browser/notifications/notification_platform_bridge_linux.cc
const namesThePage = /chrom|brave|edge|vivaldi|opera|helium|thorium/;
const linkedPage = /^<a href="https?:\/\/([^\/"<>\s]+)[^"]*">[^<]*<\/a>\s*(?:\n\n|$)/;
const plainPage = /^([^\s<>&\/]+\.[^\s<>&\/.]+|localhost(?::\d+)?)\s*(?:\n\n|$)/;

const alarmClock = /(^|\.)(clocks|kclockd?|kalarm|alarm-clock-applet)$/;
const ours = /^(muda|caelestia(-shell)?|quickshell)$/;

function low(text) {
    return String(text ?? "").trim().toLowerCase().slice(0, 200);
}

function pageOf(body) {
    return (linkedPage.exec(body) ?? plainPage.exec(body))?.[1].toLowerCase().slice(0, 200) ?? "";
}

function plain(name) {
    return name.replace(/[<>&]/g, "").slice(0, 80);
}

function identity(appName, body, hints, kind) {
    const entry = low(hints?.["desktop-entry"]).replace(/\.desktop$/, "");
    const name = low(appName);
    if (hints?.["x-muda"] || ours.test(name) || alarmClock.test(entry) || kind && !kind.quietable || !entry && !name)
        return null;
    const found = namesThePage.test(entry) ? pageOf(String(body)) : "";
    return found ? { id: `page:${entry}|${found}`, page: found } : { id: entry ? `entry:${entry}` : `name:${name}`, page: "" };
}

function chosen(sender) {
    return Object.keys(standard).some(key => (sender[key] ?? standard[key]) !== standard[key]);
}

function latestFirst(senders) {
    return Object.keys(senders).map(id => Object.assign({ id }, standard, senders[id])).sort((a, b) => b.last - a.last);
}

function heard(senders, sender, at) {
    const next = Object.assign({}, senders, {
        [sender.id]: Object.assign({}, senders[sender.id], { name: sender.name, within: sender.within, icon: sender.icon, last: at })
    });
    const forgotten = latestFirst(next).filter(s => !chosen(s)).slice(most);
    forgotten.forEach(s => delete next[s.id]);
    return next;
}
