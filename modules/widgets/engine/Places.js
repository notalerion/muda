// SPDX-License-Identifier: GPL-3.0-or-later
// New: the sums of Engine, Arrange, Board and OnDesktop, once and without a picture
// Where widgets lie. A box is { x, y, width, height }, a room of the file [width, height]
.pragma library

const edge = 24;
const gap = 12;
const start = 48;
const barBelow = 72;
const reach = 8;

function between(low, value, high) {
    return Math.max(low, Math.min(value, high));
}

function inside(at, box, room) {
    return { x: between(0, at.x, room.width - box.width), y: between(0, at.y, room.height - box.height) };
}

function overlap(a, b, apart = 0) {
    return a.x < b.x + b.width + apart && b.x < a.x + a.width + apart && a.y < b.y + b.height + apart && b.y < a.y + a.height + apart;
}

function holds(box, x, y) {
    return x > box.x && x < box.x + box.width && y > box.y && y < box.y + box.height;
}

// Pixel art grows by whole pixels
function fit(info, zoom) {
    return info?.grid ? between(1, Math.round(zoom * info.grid), 9) / info.grid : between(0.4, Math.round(zoom * 20) / 20, 3);
}

// `fixed` [0, 0.5 or 1 across, the same down] keeps it at a side or in the middle, whatever its size or the screen
function spot(desktop, width, height, room) {
    const f = desktop.fixed;
    const at = f ? {
        x: 32 + (room.width - 64 - width) * f[0],
        y: f[1] === 0.5 ? (room.height - height) / 2 : f[1] === 0 ? 32 : room.height - 80 - height
    } : desktop;
    const free = inside(at, { width, height }, room);
    return { x: Math.round(free.x), y: Math.round(free.y) };
}

// --- Ready-made desktops (Layouts.js) ---

function planFor(layout, room) {
    if (room.height > room.width)
        return layout.upright ?? layout;
    return room.height / room.width < 0.6 ? layout.low ?? layout : layout;
}

function along(place, room, length) {
    return Math.round(place < 0 ? room - length + place : place <= 1 ? (room - length) * place : place);
}

function spread(layout, room, measure, infoOf) {
    const plan = planFor(layout, room);
    const s = plan.stage ? Math.min(room.width / plan.stage[0], room.height / plan.stage[1]) : 1;
    const height = plan.stage ? room.height : room.height - barBelow;
    const part = place => place > 0 && place <= 1 ? place : place * s;
    return plan.items.map(([id, size, x, y, dress, wanted]) => {
        const own = measure(id, size), info = infoOf(id);
        const free = plan.stage && !info?.grid;
        const zoom = free ? wanted * s : fit(info, plan.stage ? wanted * s : Math.min(wanted, room.width * 0.86 / own.width));
        return { id, size, dress, zoom, x: along(part(x), room.width, own.width * zoom), y: along(part(y), height, own.height * zoom) };
    });
}

// --- Another size of the screen: `room` a place was chosen for, `home` that place while it is another one, `places`
// { upright, wide } the last one chosen by hand on a screen of each shape ---

function same(a, b) {
    return a.join() === b.join();
}

function shape(room) {
    return room[1] > room[0] ? "upright" : "wide";
}

function scaled(place, room) {
    const s = Math.min(room[0] / place.room[0], room[1] / place.room[1]);
    return { x: Math.round(place.x * s), y: Math.round(place.y * s), zoom: place.zoom * s };
}

function settled(desktop, room) {
    const places = Object.assign({}, desktop.places);
    for (const place of [desktop.home, { x: desktop.x, y: desktop.y, zoom: desktop.zoom ?? 1, room }])
        if (place?.room)
            places[shape(place.room)] = place;
    return Object.assign({}, desktop, { room, places, home: undefined, plan: undefined });
}

function moved(desktop, room) {
    const { places } = settled(desktop, desktop.room);
    const own = room ? places[shape(room)] : null;
    return Object.assign({}, desktop, { places, home: undefined }, own ? scaled(own, room) : {});
}

function shown(desktop, screens) {
    if (!desktop || screens.length === 0 || screens.includes(desktop.screen))
        return desktop ?? null;
    return Object.assign({}, desktop, screens.includes(desktop.guest?.screen) ? desktop.guest : { screen: screens[0] });
}

function guest(at) {
    return { screen: at.screen, x: at.x, y: at.y, zoom: at.zoom ?? 1, fixed: at.fixed ?? null };
}

// before: the room it had when the file does not say; planned(room): its place in the layout it came with, null once touched
function fitted(d, room, before, planned) {
    if (!room)
        return d;
    const home = d.home ?? { x: d.x, y: d.y, zoom: d.zoom ?? 1, room: d.room ?? before ?? room };
    if (same(d.home ? d.room : home.room, room)) {
        const plan = d.home ? null : planned(room);
        return plan && (plan.x !== d.x || plan.y !== d.y || plan.zoom !== d.zoom) ? Object.assign({}, d, { x: plan.x, y: plan.y, zoom: plan.zoom }) : d;
    }
    if (same(home.room, room))
        return Object.assign({}, d, home, { home: undefined });
    const own = d.places?.[shape(room)];
    if (own)
        return Object.assign({}, d, scaled(own, room), { room, home: same(own.room, room) ? undefined : own });
    const to = planned(room) ?? scaled(home, room);
    return Object.assign({}, d, { x: to.x, y: to.y, zoom: to.zoom, room, home });
}

// --- Free places and lines to snap to ---

// The first from the left, then from the top: a box that cannot go further left or up touches the start or another one
function freePlace(boxes, width, height, room) {
    const after = (from, length) => [start, ...boxes.map(b => b[from] + b[length] + gap)].filter(at => at >= start).sort((a, b) => a - b);
    const downs = after("y", "height").filter(y => y + height < room.height - 2 * start);
    for (const x of after("x", "width").filter(x => x + width < room.width)) {
        const y = downs.find(y => !boxes.some(b => overlap({ x, y, width, height }, b, gap)));
        if (y !== undefined)
            return { x, y };
    }
    return { x: start, y: start };
}

function lines(at, length) {
    return [at, at + length / 2, at + length];
}

// Edges and middles of the others and of the screen: { at, mark }, mark -1 for none
function snapped(at, length, others, room) {
    for (const mark of [room / 2, edge, room - edge, ...others])
        for (const [n, line] of lines(at, length).entries())
            if (Math.abs(line - mark) < reach)
                return { at: mark - length * n / 2, mark };
    return { at: Math.round(at), mark: -1 };
}

// others: null when nothing is to snap
function snap(box, others, room) {
    if (!others)
        return Object.assign(inside({ x: Math.round(box.x), y: Math.round(box.y) }, box, room), { guides: { x: -1, y: -1 } });
    const x = snapped(box.x, box.width, [].concat(...others.map(o => lines(o.x, o.width))), room.width);
    const y = snapped(box.y, box.height, [].concat(...others.map(o => lines(o.y, o.height))), room.height);
    return Object.assign(inside({ x: x.at, y: y.at }, box, room), { guides: { x: x.mark, y: y.mark } });
}

// --- The board: each goes to the shortest column ---

function columns(cards, count, width, apart) {
    const tops = Array(count).fill(0);
    const boxes = {};
    for (const { key, height } of cards) {
        const column = tops.indexOf(Math.min(...tops));
        boxes[key] = { x: column * (width + apart), y: tops[column], width, height };
        tops[column] += height + apart;
    }
    return { boxes, height: Math.max(0, Math.max(...tops) - apart) };
}

// --- The windows of the desktop: "glass 0.1 DP-1" for each key (OnDesktop.qml) ---

// boxes: { key, screen, glass, x, y, width, height }, from the lowest to the one on top
function homes(boxes) {
    const levels = [];
    for (const box of boxes) {
        const below = levels.filter(o => o.box.screen === box.screen && overlap(o.box, box));
        levels.push({ box, level: Math.max(box.glass ? 1 : 0, ...below.map(o => o.box.glass === box.glass ? o.level : o.level + 1)) });
    }
    levels.sort((a, b) => a.level - b.level);
    const out = {};
    for (const { box, level } of levels) {
        const upTo = levels.filter(o => o.box.screen === box.screen && o.level <= level).map(o => o.level);
        out[box.key] = `${box.glass ? "glass" : "plain"} ${[...new Set(upTo)].join(".")} ${box.screen}`;
    }
    return out;
}
