// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/bar/windows/tasks.js: which programs stand in a bar, without their places
.pragma library

function table(list, keyOf) {
    const out = {};
    for (const e of list)
        out[keyOf(e)] = e;
    return out;
}

function ranked(list, keyOf, order) {
    const place = {};
    order.forEach((key, i) => place[key] = i);
    return list.map((e, i) => [e, place[keyOf(e)] ?? order.length, i]).sort((a, b) => a[1] - b[1] || a[2] - b[2]).map(x => x[0]);
}

function titled(name) {
    return name.replace(/[-_]/g, " ").replace(/\w\S*/g, word => word.charAt(0).toUpperCase() + word.slice(1).toLowerCase());
}

function filled(button, windows) {
    return Object.assign({}, button, { windows: windows, active: windows.some(w => w.activated), minimized: windows.filter(w => w.isMinimized).length });
}

function groups(windows, pins, order, programOf, starting) {
    const all = new Map();
    const groupOf = program => {
        if (!all.has(program.key))
            all.set(program.key, { program: program, windows: [], pinned: false, starting: false });
        return all.get(program.key);
    };
    for (const pin of pins)
        groupOf(programOf(pin, true)).pinned = true;
    for (const w of windows)
        groupOf(programOf(w.appId || w.title || w.address, Boolean(w.appId))).windows.push(w);
    for (const id of starting)
        groupOf(programOf(id, true)).starting = true;
    const list = [...all.values()].map(g => filled(Object.assign({ group: g.program.key, label: "", pinned: g.pinned, starting: g.starting }, g.program), g.windows));
    return ranked(list, b => b.key, order);
}

function separate(groups, titleOf) {
    return [].concat(...groups.map(g => g.windows.length === 0 ? [g]
        : g.windows.map((w, i) => filled(Object.assign({}, g, { starting: g.starting && i === g.windows.length - 1, key: `${g.key}@${w.address}`, label: titleOf(w) || g.name }), [w]))));
}

function same(a, b) {
    return a.name === b.name && a.icon === b.icon && a.appId === b.appId && a.label === b.label && a.pinned === b.pinned && a.starting === b.starting
        && a.windows.length === b.windows.length && a.windows.every((w, i) => w === b.windows[i]);
}
