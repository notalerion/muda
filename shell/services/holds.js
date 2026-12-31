// SPDX-License-Identifier: GPL-3.0-or-later
.pragma library

function same(a, b) {
    return typeof a === "number" && typeof b === "number" ? Math.abs(a - b) < 0.5 : a === b;
}

function find(held, who) {
    return held?.by.find(h => h.who === who);
}

function followed(held, now) {
    if (!held)
        return { was: now, by: [] };
    return same(held.by[held.by.length - 1].set, now) ? held : { was: now, by: held.by.map(h => ({ who: h.who, set: now })) };
}

function take(held, who, now, set) {
    const seen = followed(held, now);
    return { was: seen.was, by: [...seen.by.filter(h => h.who !== who), { who, set }] };
}

function give(held, who, now) {
    const seen = followed(held, now);
    const by = seen.by.filter(h => h.who !== who);
    return { held: by.length > 0 ? { was: seen.was, by } : undefined, value: by.length > 0 ? by[by.length - 1].set : seen.was };
}
