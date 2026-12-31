// SPDX-License-Identifier: GPL-3.0-or-later
// From: slots/bar/windows/Tasks.qml, which had it between its drawing: the places of the buttons
.pragma library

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
