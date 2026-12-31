// SPDX-License-Identifier: GPL-3.0-or-later
// Where the desktop icons lie, on all screens at once. Only arithmetic: every style uses it.
//
// positions: { id: { screen, col, row, x, y } }. No `screen` means the main display, whichever that is;
// else the key of a screen (services.displays). Only `screen`: there, in the next free cell.
.pragma library

const MARGIN = 4;

function metrics(iconSize) {
    const large = iconSize === "large", small = iconSize === "small";
    return { top: large ? 8 : 6, iconPx: large ? 96 : small ? 32 : 48, cellW: large ? 120 : 76, cellH: large ? 144 : small ? 72 : 100 };
}

function grid(screen) {
    const m = metrics(screen.view.iconSize);
    return {
        cellW: m.cellW,
        cellH: m.cellH,
        cols: Math.max(1, Math.floor((screen.w - MARGIN * 2) / m.cellW)),
        rows: Math.max(1, Math.floor((screen.h - MARGIN * 2) / m.cellH)),
        taken: {}
    };
}

function clamp(v, lo, hi) {
    return Math.max(lo, Math.min(hi, v));
}

// The free cell nearest to this one, or null
function nearest(g, col, row) {
    let best = null, far = Infinity;
    for (let c = 0; c < g.cols; c++) {
        for (let r = 0; r < g.rows; r++) {
            const d = Math.hypot((c - col) * g.cellW, (r - row) * g.cellH);
            if (d < far && !g.taken[`${c}:${r}`]) {
                best = { col: c, row: r };
                far = d;
            }
        }
    }
    return best;
}

function firstFree(g) {
    for (let c = 0; c < g.cols; c++) {
        for (let r = 0; r < g.rows; r++) {
            if (!g.taken[`${c}:${r}`])
                return { col: c, row: r };
        }
    }
    return null;
}

function put(g, list, entry, cell, stray) {
    g.taken[`${cell.col}:${cell.row}`] = true;
    list.push({
        entry, id: String(entry.id), col: cell.col, row: cell.row, stray: Boolean(stray),
        x: MARGIN + cell.col * g.cellW, y: MARGIN + cell.row * g.cellH
    });
}

function sorted(entries, view) {
    const dir = view.sortAsc ? 1 : -1;
    const name = e => String(e.displayName ?? e.name ?? "");
    const byName = (a, b) => name(a).localeCompare(name(b));
    return entries.filter(Boolean).sort((a, b) => {
        if (Boolean(a.isRecycleBin) !== Boolean(b.isRecycleBin))
            return a.isRecycleBin ? -1 : 1;
        if (view.sortBy === "name")
            return Boolean(a.isDir) !== Boolean(b.isDir) ? (a.isDir ? -1 : 1) : dir * byName(a, b);
        const diff = view.sortBy === "type" ? String(a.typeGroup ?? "").localeCompare(String(b.typeGroup ?? ""))
            : Number(a[view.sortBy] ?? 0) - Number(b[view.sortBy] ?? 0);
        return diff !== 0 ? dir * diff : byName(a, b);
    });
}

// screens: [{ name, key, main, w, h, view }], mode: "own", "main" or "same".
// Answers { name of the screen: [{ entry, id, col, row, x, y, stray }] }; stray: its own screen is gone
function layout(entries, positions, screens, mode) {
    const result = {}, grids = {}, full = [];
    for (const s of screens) {
        const list = result[s.name] = [];
        if (mode === "main" && !s.main)
            continue;
        const g = grids[s.name] = grid(s);
        const moved = [], fresh = [], strays = [];
        for (const e of sorted(entries, s.view)) {
            const p = positions[e.id] ?? {};
            const home = p.screen ? screens.find(o => o.key === p.screen) : screens.find(o => o.main);
            if (mode === "own" && home !== s && !(s.main && !home))
                continue;
            if (mode !== "same" && home !== s) {
                strays.push(e);
                continue;
            }
            if (s.view.autoArrange || typeof p.col !== "number" || typeof p.row !== "number") {
                fresh.push(e);
                continue;
            }
            if (!s.view.alignToGrid && typeof p.x === "number" && typeof p.y === "number"
                && p.x >= 0 && p.y >= 0 && p.x + g.cellW <= s.w && p.y + g.cellH <= s.h) {
                const cell = { col: Math.max(0, Math.floor((p.x - MARGIN) / g.cellW)), row: Math.max(0, Math.floor((p.y - MARGIN) / g.cellH)) };
                put(g, list, e, cell, false);
                Object.assign(list[list.length - 1], { x: p.x, y: p.y });
            } else if (p.col >= 0 && p.col < g.cols && p.row >= 0 && p.row < g.rows && !g.taken[`${p.col}:${p.row}`]) {
                put(g, list, e, p, false);
            } else {
                moved.push([e, p]);
            }
        }
        // Whoever has a place keeps it; the others go around them
        for (const [e, p] of moved) {
            const cell = nearest(g, clamp(p.col, 0, g.cols - 1), clamp(p.row, 0, g.rows - 1));
            cell ? put(g, list, e, cell, false) : full.push([e, s, false]);
        }
        for (const [some, stray] of [[fresh, false], [strays, true]]) {
            for (const e of some) {
                const cell = firstFree(g);
                cell ? put(g, list, e, cell, stray) : full.push([e, s, stray]);
            }
        }
    }
    // No room left on its screen: on another one, and only when all are full in the last cell
    for (const [e, s] of full) {
        const other = mode === "own" ? screens.find(o => firstFree(grids[o.name])) : null;
        const g = grids[(other ?? s).name];
        put(g, result[(other ?? s).name], e, other ? firstFree(g) : { col: g.cols - 1, row: g.rows - 1 }, true);
    }
    return result;
}

// Positions after dropping `items` ([{ id, col, row, x, y }] as they lay, the first one was held) with the
// held icon at x, y of `target`. They keep their shape and go to the nearest free cells
function drop(items, x, y, target, screens, laid, positions, mode) {
    const next = Object.assign({}, positions);
    // What has no place of its own yet gets the one it is seen at, else it would move up
    for (const s of screens) {
        for (const it of s.view.autoArrange ? [] : laid[s.name] ?? []) {
            if (!it.stray && !Number.isFinite((next[it.id] ?? {}).col))
                next[it.id] = Object.assign({}, next[it.id], { col: it.col, row: it.row, x: it.x, y: it.y });
        }
    }
    const g = grid(target), ids = items.map(i => i.id), lead = items[0];
    for (const it of laid[target.name] ?? []) {
        if (!ids.includes(it.id))
            g.taken[`${it.col}:${it.row}`] = true;
    }
    const cols = items.map(i => i.col - lead.col), rows = items.map(i => i.row - lead.row);
    const fit = (v, off, n) => clamp(v, -Math.min(...off), Math.max(-Math.min(...off), n - 1 - Math.max(...off)));
    const col = fit(Math.floor((x + g.cellW / 2 - MARGIN) / g.cellW), cols, g.cols);
    const row = fit(Math.floor((y + g.cellH / 2 - MARGIN) / g.cellH), rows, g.rows);
    items.forEach((it, i) => {
        const was = positions[it.id] ?? {};
        const place = {};
        if (mode === "same" ? was.screen : !target.main)
            place.screen = mode === "same" ? was.screen : target.key;
        if (!target.view.autoArrange) {
            const want = { col: clamp(col + cols[i], 0, g.cols - 1), row: clamp(row + rows[i], 0, g.rows - 1) };
            const free = target.view.alignToGrid ? nearest(g, want.col, want.row) ?? want : want;
            g.taken[`${free.col}:${free.row}`] = true;
            Object.assign(place, free, { x: MARGIN + free.col * g.cellW, y: MARGIN + free.row * g.cellH });
            if (!target.view.alignToGrid) {
                place.x = Math.round(clamp(x + it.x - lead.x, MARGIN, Math.max(MARGIN, target.w - g.cellW - MARGIN)));
                place.y = Math.round(clamp(y + it.y - lead.y, MARGIN, Math.max(MARGIN, target.h - g.cellH - MARGIN)));
                place.col = Math.floor((place.x - MARGIN) / g.cellW);
                place.row = Math.floor((place.y - MARGIN) / g.cellH);
            }
        }
        next[it.id] = place;
    });
    return next;
}
