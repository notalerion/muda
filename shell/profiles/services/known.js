// SPDX-License-Identifier: GPL-3.0-or-later
// From: known.qml. Values only
.pragma library

const NOT_A_DEVICE = /virtual|power-button|sleep-button|video-bus|consumer-control|system-control|hotkeys|lid-switch|trackpoint/i;

// The engine has no Object.fromEntries
function gather(pairs) {
    const out = {};
    for (const [key, value] of pairs)
        out[key] = value;
    return out;
}

function without(table, key) {
    return gather(Object.entries(table ?? {}).filter(([name]) => name !== key));
}

function setsWithout(sets, screen) {
    return gather(Object.entries(sets ?? {}).filter(([name]) => !name.split(" + ").includes(screen)));
}

function sameKeys(a, b) {
    return a.length === b.length && a.every(k => b.includes(k));
}

function named(data, mark, key) {
    const text = JSON.stringify(data);
    if (!text.includes(mark))
        return null;
    const next = JSON.parse(text.split(mark).join(JSON.stringify(key).slice(1, -1)));
    if (next.sets)
        next.sets = gather(Object.entries(next.sets).map(([name, set]) => [name.split(" + ").sort().join(" + "), set]));
    return next;
}

function devicesOf(answer) {
    const names = list => (list ?? []).map(d => d.name).filter(n => !NOT_A_DEVICE.test(n));
    const entry = (name, kind) => ({ name, kind, title: name.replace(/-+/g, " ").replace(/\b\w/g, c => c.toUpperCase()) });
    const pointers = names(answer.mice);
    return [
        ...pointers.map(n => entry(n, /touchpad|trackpad/i.test(n) ? "touchpad" : "mouse")),
        ...names(answer.keyboards).filter(n => !pointers.includes(n)).map(n => entry(n, "keyboard"))
    ];
}

function deviceLine(name, own, enabled) {
    const parts = [];
    if (typeof own.speed === "number")
        parts.push(`sensitivity = ${Math.max(-1, Math.min(1, own.speed)).toFixed(2)}`);
    if (typeof own.natural === "boolean")
        parts.push(`natural_scroll = ${own.natural}`);
    if (/^[a-z]{2,10}$/.test(own.layout ?? ""))
        parts.push(`kb_layout = "${own.layout}"`);
    if (enabled !== undefined)
        parts.push(`enabled = ${enabled}`);
    return /^[\w .:()+-]+$/.test(name) && parts.length > 0 ? `hl.device({ name = "${name}", ${parts.join(", ")} })` : "";
}
