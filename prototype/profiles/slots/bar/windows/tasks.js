// SPDX-License-Identifier: GPL-3.0-or-later
// From: slots/bar/windows/Tasks.qml, which had it between its drawing
.pragma library

function table(list, keyOf) {
    const out = {};
    for (const e of list)
        out[keyOf(e)] = e;
    return out;
}

function ranked(list, rank) {
    return list.map((e, i) => [e, rank(e), i]).sort((a, b) => a[1] - b[1] || a[2] - b[2]).map(x => x[0]);
}

function placeIn(keys) {
    return key => {
        const at = keys.indexOf(key);
        return at < 0 ? keys.length : at;
    };
}

function groups(windows, pins, showPins, order, programOf) {
    const all = {};
    const list = [];
    const groupOf = name => {
        const program = programOf(name);
        if (!all[program.key]) {
            all[program.key] = Object.assign({ group: program.key, label: "", pinned: false, toplevels: [] }, program);
            list.push(all[program.key]);
        }
        return all[program.key];
    };
    const pinned = pins.map(p => programOf(p).key);
    if (showPins)
        pins.forEach(groupOf);
    for (const w of windows)
        groupOf(w.appId || w.title || w.address).toplevels.push(w);
    for (const g of list)
        g.pinned = pinned.includes(g.key);
    const place = placeIn(order);
    return ranked(list, g => place(g.key));
}

function separate(groups, titleOf) {
    return [].concat(...groups.map(g => g.toplevels.length === 0 ? [g]
        : g.toplevels.map(w => Object.assign({}, g, { key: `${g.key}@${w.address}`, label: titleOf(w) || g.displayName, toplevels: [w] }))));
}

function widthOf(buttons, sizes) {
    return buttons.reduce((sum, b) => sum + (b.label ? sizes.wide : sizes.cell), Math.max(0, buttons.length - 1) * sizes.gap);
}

function arrange(buttons, room, sizes) {
    let fit = buttons.length;
    if (widthOf(buttons, sizes) > room) {
        const left = room - sizes.cell - sizes.gap;
        while (fit > 0 && widthOf(buttons.slice(0, fit), sizes) + sizes.gap > left)
            fit--;
    }
    const shown = buttons.slice(0, fit);
    const places = {};
    shown.forEach((b, i) => places[b.key] = widthOf(shown.slice(0, i), sizes) + (i > 0 ? sizes.gap : 0));
    return { shown: shown, hidden: buttons.slice(fit), places: places };
}

function carried(shown, hidden, own, x, sizes) {
    const others = shown.filter(b => b !== own);
    let at = 0;
    let left = 0;
    for (const b of others) {
        const w = widthOf([b], sizes) + sizes.gap;
        if (left + w / 2 < x)
            at++;
        left += w;
    }
    others.splice(at, 0, own);
    return others.concat(hidden).map(b => b.key);
}
