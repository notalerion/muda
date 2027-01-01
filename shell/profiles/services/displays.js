// SPDX-License-Identifier: GPL-3.0-or-later
// From: displays.qml and known.qml. The rules for screens, values only: { name, key, width, height, rate, x, y, scale, transform, ... },
// width and height as the panel has them. hypr/utils/screens.lua and hypr/hyprland/displays.lua have what is needed before the shell runs
.pragma library

const SCALES = [1, 1.25, 1.5, 1.75, 2, 2.25, 2.5, 3, 3.5];
const SHORT_SIDE_LEAST = 480;
const LEVEL_WITHIN = 40;
const TOUCH_LEAST = 80;

function isPanel(name) {
    return /^(eDP|LVDS|DSI)/.test(name);
}

// desc:TEXT, with #SUM if there is one, and @CONNECTOR for the same screen twice
function keys(outputs, sums) {
    const own = outputs.map(o => o.description ? `desc:${o.description}${sums[o.name] ? "#" + sums[o.name] : ""}` : "");
    return outputs.map((o, i) => own[i] === "" ? o.name : own.indexOf(own[i]) !== own.lastIndexOf(own[i]) ? `${own[i]}@${o.name}` : own[i]);
}

function withoutSum(key) {
    return key.replace(/#[0-9a-f]+$/i, "");
}

function keptFor(kept, key) {
    const plain = withoutSum(key.replace(/@[\w-]+$/, ""));
    const withSum = key === plain ? Object.keys(kept ?? {}).filter(k => k !== plain && withoutSum(k) === plain) : [];
    return kept?.[key] ?? (withSum.length === 1 ? kept[withSum[0]] : kept?.[plain]);
}

function modesOf(o) {
    const out = [];
    for (const text of [`${o.width}x${o.height}@${o.refreshRate}`, ...(o.availableModes ?? [])]) {
        const m = String(text).match(/^(\d+)x(\d+)@([\d.]+)/);
        if (!m)
            continue;
        const [width, height, rate] = m.slice(1).map(Number);
        if (!out.some(n => n.width === width && n.height === height && Math.abs(n.rate - rate) < 0.02))
            out.push({ width, height, rate });
    }
    return out;
}

function calmRate(size, modes, own) {
    const rates = modes.filter(m => m.width === size.width && m.height === size.height && m.rate >= 47).map(m => m.rate);
    const calm = nearest(rates, rate => Math.abs(rate - 60)) ?? 0;
    return calm < own - 1 ? calm : 0;
}

function millimetres(o) {
    const { physicalWidth: w, physicalHeight: h } = o;
    if (!(w > 0 && h > 0))
        return null;
    return o.transform % 2 ? { w: h, h: w } : { w, h };
}

const FIELDS = ["name", "description", "model", "width", "height", "refreshRate", "availableModes", "x", "y", "scale", "transform", "physicalWidth", "physicalHeight",
    "hardwareDetails", "vrrCapable", "hdr", "bt2020"];

function told(outputs) {
    return JSON.stringify(outputs, (name, value) => !isNaN(name) || FIELDS.includes(name) ? value : undefined);
}

function listOf(outputs, sums) {
    const named = keys(outputs, sums);
    return outputs.map((o, i) => ({
                name: o.name,
                key: named[i],
                model: String(o.model ?? ""),
                width: o.width,
                height: o.height,
                rate: Number(o.refreshRate),
                x: o.x,
                y: o.y,
                scale: Number(o.scale),
                transform: Number(o.transform ?? 0),
                mm: millimetres(o),
                can: { vrr: Boolean(o.hardwareDetails?.vrrCapable), hdr: Boolean(o.hardwareDetails?.hdr && o.hardwareDetails?.bt2020) },
                modes: modesOf(o)
            }));
}

function size(s) {
    const w = Math.round(s.width / s.scale);
    const h = Math.round(s.height / s.scale);
    return s.transform % 2 ? { w: h, h: w } : { w, h };
}

// Hyprland takes only scales in steps of 1/120 that leave whole pixels: the nearest one to each of Windows
function scalesFor(s) {
    const out = [];
    for (const wanted of SCALES) {
        let best = 0;
        for (let n = Math.ceil(wanted * 111); n <= wanted * 129; n++) {
            if (s.width * 120 % n === 0 && s.height * 120 % n === 0 && Math.abs(n - wanted * 120) < Math.abs(best - wanted * 120))
                best = n;
        }
        const scale = best / 120;
        if (best > 0 && !out.includes(scale) && Math.min(s.width, s.height) / scale >= SHORT_SIDE_LEAST)
            out.push(scale);
    }
    return out;
}

// The chosen one, else the panel of a laptop, else the largest that is not upright, else the one at 0,0. Never by the order
// of plugging in. M.main() in hypr/hyprland/displays.lua says the same
function mainOf(list, chosen, lidClosed) {
    const open = list.filter(s => !(lidClosed && isPanel(s.name)));
    const all = open.length > 0 ? open : list;
    for (const wanted of chosen) {
        const found = wanted ? all.find(s => s.key === wanted || s.name === wanted) : null;
        if (found)
            return found.name;
    }
    const zero = s => Number(s.x === 0 && s.y === 0);
    const area = s => s.width * s.height;
    const flat = all.filter(s => size(s).w >= size(s).h).sort((a, b) => area(b) - area(a) || zero(b) - zero(a));
    return (all.find(s => isPanel(s.name)) ?? flat[0] ?? all.find(zero) ?? all[0])?.name ?? "";
}

function changed(s, part) {
    const next = Object.assign({}, s, part);
    if ((next.width !== s.width || next.height !== s.height) && !scalesFor(next).some(v => Math.abs(v - next.scale) < 0.001))
        next.scale = 1;
    return next;
}

function same(a, b) {
    return ["width", "height", "x", "y", "transform"].every(k => a[k] === b[k]) && Math.abs(a.scale - b.scale) < 0.01 && Math.abs(a.rate - b.rate) < 0.1;
}

function besideMain(main, others) {
    const right = s => s.x + size(s).w;
    const taken = others.some(s => s !== main && s.x >= right(main));
    return { x: taken ? Math.max(...others.map(right)) : right(main), y: main.y };
}

function spotsAt(p, s) {
    const along = (at, own, from, long) => {
        const v = Math.max(from - own + TOUCH_LEAST, Math.min(from + long - TOUCH_LEAST, at));
        return Math.round([from, from + long - own].find(e => Math.abs(e - v) <= LEVEL_WITHIN) ?? v);
    };
    const x = along(s.x, s.w, p.x, p.w), y = along(s.y, s.h, p.y, p.h);
    return [{ x: p.x - s.w, y }, { x: p.x + p.w, y }, { x, y: p.y - s.h }, { x, y: p.y + p.h }];
}

function gap(a, b) {
    return Math.hypot(Math.max(0, a.x - b.x - b.w, b.x - a.x - a.w), Math.max(0, a.y - b.y - b.h, b.y - a.y - a.h));
}

function overlap(a, b) {
    return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
}

function nearest(list, distance) {
    return list.reduce((best, each) => best === null || distance(each) < distance(best) ? each : best, null);
}

function settle(screens, first) {
    let rest = screens.map(s => Object.assign({}, s, size(s)));
    const placed = [];
    while (rest.length > 0) {
        const s = placed.length === 0 ? rest.find(r => r.name === first) ?? rest[0] : nearest(rest, r => Math.min(...placed.map(p => gap(p, r))));
        rest = rest.filter(r => r !== s);
        const free = [].concat(...placed.map(p => spotsAt(p, s))).filter(at => !placed.some(p => overlap(Object.assign({}, s, at), p)));
        placed.push(Object.assign(s, nearest(free, at => Math.hypot(at.x - s.x, at.y - s.y))));
    }
    const left = Math.min(...placed.map(s => s.x));
    const top = Math.min(...placed.map(s => s.y));
    return placed.map(s => Object.assign(s, { x: s.x - left, y: s.y - top }));
}
