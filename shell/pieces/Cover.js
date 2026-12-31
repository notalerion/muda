// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at isCovered in shell/services/Hypr.qml (a share of the whole screen, not one place on it)
.pragma library

const GAP_BETWEEN_TILES = 20;

function grown(r, by) {
    return { x: r.x - by, y: r.y - by, width: r.width + 2 * by, height: r.height + 2 * by };
}

function without(r, w) {
    const left = Math.max(r.x, w.x), right = Math.min(r.x + r.width, w.x + w.width);
    const top = Math.max(r.y, w.y), bottom = Math.min(r.y + r.height, w.y + w.height);
    if (left >= right || top >= bottom)
        return [r];
    return [
        { x: r.x, y: r.y, width: r.width, height: top - r.y },
        { x: r.x, y: bottom, width: r.width, height: r.y + r.height - bottom },
        { x: r.x, y: top, width: left - r.x, height: bottom - top },
        { x: right, y: top, width: r.x + r.width - right, height: bottom - top }
    ].filter(part => part.width > 0 && part.height > 0);
}

function hides(windows, place) {
    return windows.map(w => grown(w, GAP_BETWEEN_TILES / 2)).reduce((left, w) => [].concat(...left.map(part => without(part, w))), [place]).length === 0;
}
