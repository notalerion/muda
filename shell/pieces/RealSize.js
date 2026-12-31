// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at TwinDesk's layout-world.js and the display settings of Windows, KDE and GNOME, which all draw by pixels.
// Screens drawn as large as they are; Qt and TwinDesk's window load it. A screen: { x, y, w, h in pixels, mm: { w, h } or nothing }

const REAL_SHARES = [1, 0.75, 0.5, 0.25, 0];
const REAL_SIDES = ["left", "right", "top", "bottom"];

function realUpright(side) {
    return side === "left" || side === "right";
}

function realAlong(s, side) {
    return realUpright(side) ? { from: s.y, long: s.h } : { from: s.x, long: s.w };
}

function realEdge(s, side) {
    return ({ left: s.x, right: s.x + s.w, top: s.y, bottom: s.y + s.h })[side];
}

function realOverlap(a, b) {
    return {
        w: Math.min(a.x + a.w, b.x + b.w) - Math.max(a.x, b.x),
        h: Math.min(a.y + a.h, b.y + b.h) - Math.max(a.y, b.y)
    };
}

function realTouch(a, b) {
    const both = realOverlap(a, b);
    if (both.h >= 1 && Math.abs(both.w) < 1.5)
        return { side: a.x < b.x ? "right" : "left", shared: both.h };
    if (both.w >= 1 && Math.abs(both.h) < 1.5)
        return { side: a.y < b.y ? "bottom" : "top", shared: both.w };
    return null;
}

function realBeside(to, size, side, share) {
    const upright = realUpright(side);
    const edge = realAlong(to, side);
    const long = upright ? size.h : size.w;
    const along = edge.from + share * (edge.long + long) - long;
    const across = ({ left: to.x - size.w, right: to.x + to.w, top: to.y - size.h, bottom: to.y + to.h })[side];
    return upright ? { x: across, y: along } : { x: along, y: across };
}

function realShare(to, s, side) {
    const edge = realAlong(to, side);
    const own = realAlong(s, side);
    return (own.from + own.long - edge.from) / (edge.long + own.long);
}

function realPlaced(screens, sizes, unit) {
    const out = screens.map(() => null);
    out[0] = Object.assign({}, screens[0], sizes[0], { x: screens[0].x * unit, y: screens[0].y * unit });
    while (out.includes(null)) {
        let best = null;
        for (let i = 0; i < screens.length; i++) {
            for (let k = 0; out[i] && k < screens.length; k++) {
                const touch = out[k] ? null : realTouch(screens[i], screens[k]);
                if (touch && (!best || touch.shared > best.shared))
                    best = { i, k, side: touch.side, shared: touch.shared };
            }
        }
        const k = best ? best.k : out.indexOf(null);
        const at = best
            ? realBeside(out[best.i], sizes[k], best.side, realShare(screens[best.i], screens[k], best.side))
            : { x: out[0].x + (screens[k].x - screens[0].x) * unit, y: out[0].y + (screens[k].y - screens[0].y) * unit };
        out[k] = Object.assign({}, screens[k], sizes[k], at);
    }
    return out;
}

function realFits(screens, drawn) {
    for (let i = 0; i < drawn.length; i++) {
        for (let k = i + 1; k < drawn.length; k++) {
            const both = realOverlap(drawn[i], drawn[k]);
            const slack = Math.min(drawn[i].w, drawn[i].h, drawn[k].w, drawn[k].h) / 10;
            if (both.w > slack / 10 && both.h > slack / 10)
                return false;
            if (realTouch(screens[i], screens[k]) && Math.min(both.w, both.h) < -slack)
                return false;
        }
    }
    return true;
}

// The same screens, in the same order, as they are drawn: what touches still touches, nothing covers another
function drawnScreens(screens) {
    if (screens.length === 0)
        return [];
    const known = screens.filter(s => s.mm);
    const unit = known.length > 0 ? known.reduce((sum, s) => sum + s.mm.w / s.w, 0) / known.length : 1;
    for (const real of REAL_SHARES) {
        const sizes = screens.map(s => ({
            w: s.w * unit * (1 - real) + (s.mm ? s.mm.w : s.w * unit) * real,
            h: s.h * unit * (1 - real) + (s.mm ? s.mm.h : s.h * unit) * real
        }));
        const drawn = realPlaced(screens, sizes, unit);
        if (real === 0 || realFits(screens, drawn))
            return drawn;
    }
}

function realCovers(screens, moves, shift) {
    return screens.some(m => moves(m) && screens.some(o => {
        const both = realOverlap(Object.assign({}, m, { x: m.x + shift.x, y: m.y + shift.y }), o);
        return !moves(o) && both.w > 1 && both.h > 1;
    }));
}

function realShares(to, s, side, dropped) {
    const own = realAlong(s, side).long;
    const other = realAlong(to, side).long;
    const level = [own, other, (own + other) / 2].map(v => ({ share: v / (own + other), level: true }));
    return [{ share: Math.max(0.05, Math.min(0.95, dropped)), level: false }, ...level];
}

// The screens that `moves` picks were dragged by { x, y } on the drawing: how far that is in pixels, or null alone
function droppedBy(screens, drawn, moves, by) {
    let best = null;
    screens.forEach((s, i) => {
        if (!moves(s))
            return;
        const hand = Object.assign({}, drawn[i], { x: drawn[i].x + by.x, y: drawn[i].y + by.y });
        screens.forEach((to, k) => {
            if (moves(to))
                return;
            for (const side of REAL_SIDES) {
                for (const { share, level } of realShares(to, s, side, realShare(drawn[k], hand, side))) {
                    const there = realBeside(drawn[k], hand, side, share);
                    const at = realBeside(to, s, side, share);
                    const shift = { x: at.x - s.x, y: at.y - s.y };
                    const shared = realTouch(to, Object.assign({}, s, at))?.shared ?? 0;
                    const enough = Math.min(realAlong(s, side).long, realAlong(to, side).long) / 2;
                    const small = Math.min(hand.w, hand.h);
                    const far = Math.hypot(there.x - hand.x, there.y - hand.y) + Math.max(0, 1 - shared / enough) * small / 5 + (level ? 0 : small / 12) + (realCovers(screens, moves, shift) ? hand.w + hand.h : 0);
                    if (!best || far < best.far - 0.5 || (far < best.far + 0.5 && shared > best.shared))
                        best = { far, shared, shift: { x: Math.round(shift.x), y: Math.round(shift.y) } };
                }
            }
        });
    });
    return best && best.shift;
}

function drawnEdge(screens, drawn, owns, edge) {
    const middle = (edge.from + edge.to) / 2;
    const i = screens.findIndex(s => {
        const own = realAlong(s, edge.side);
        return owns(s) && Math.abs(realEdge(s, edge.side) - edge.at) < 1.5 && middle > own.from && middle < own.from + own.long;
    });
    if (i < 0)
        return null;
    const was = realAlong(screens[i], edge.side);
    const now = realAlong(drawn[i], edge.side);
    const on = v => now.from + (v - was.from) / was.long * now.long;
    return Object.assign({}, edge, { at: realEdge(drawn[i], edge.side), from: on(edge.from), to: on(edge.to) });
}
