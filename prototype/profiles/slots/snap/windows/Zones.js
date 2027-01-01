// SPDX-License-Identifier: GPL-3.0-or-later
// From: hypr/hyprland/zones.lua, which puts the windows there: the same zones and the same sum.
.pragma library

const HALVES = [1, 1], THIRDS = [1, 1, 1], UNEVEN = [65, 35], MIDDLE = [1, 2, 1];

const ZONES = {
    "maximize": {},
    "left": { across: [HALVES, 0] },
    "right": { across: [HALVES, 1] },
    "top": { down: [HALVES, 0] },
    "bottom": { down: [HALVES, 1] },
    "top-left": { across: [HALVES, 0], down: [HALVES, 0] },
    "top-right": { across: [HALVES, 1], down: [HALVES, 0] },
    "bottom-left": { across: [HALVES, 0], down: [HALVES, 1] },
    "bottom-right": { across: [HALVES, 1], down: [HALVES, 1] },
    "left-65": { across: [UNEVEN, 0] },
    "right-35": { across: [UNEVEN, 1] },
    "top-65": { down: [UNEVEN, 0] },
    "bottom-35": { down: [UNEVEN, 1] },
    "third-left": { across: [THIRDS, 0] },
    "third-center": { across: [THIRDS, 1] },
    "third-right": { across: [THIRDS, 2] },
    "vthird-top": { down: [THIRDS, 0] },
    "vthird-middle": { down: [THIRDS, 1] },
    "vthird-bottom": { down: [THIRDS, 2] },
    "quarter-25-left": { across: [MIDDLE, 0] },
    "center-50": { across: [MIDDLE, 1] },
    "quarter-25-right": { across: [MIDDLE, 2] }
};

const LANDSCAPE = [
    ["left", "right"],
    ["left-65", "right-35"],
    ["third-left", "third-center", "third-right"],
    ["left", "top-right", "bottom-right"],
    ["top-left", "top-right", "bottom-left", "bottom-right"],
    ["quarter-25-left", "center-50", "quarter-25-right"]
];

const PORTRAIT = [
    ["top", "bottom"],
    ["top-65", "bottom-35"],
    ["vthird-top", "vthird-middle", "vthird-bottom"],
    ["top-left", "top-right", "bottom-left", "bottom-right"],
    ["left", "right"],
    ["maximize"]
];

function part(length, gap, split) {
    if (!split)
        return [0, length];
    const [weights, wanted] = split;
    let from = 0;
    let left = length - gap * (weights.length - 1);
    let heavy = weights.reduce((sum, weight) => sum + weight);
    for (const weight of weights.slice(0, wanted)) {
        const size = Math.round(left * weight / heavy);
        from += size + gap;
        left -= size;
        heavy -= weight;
    }
    return [from, Math.round(left * weights[wanted] / heavy)];
}

function rect(zone, width, height, edge, gap) {
    const [x, w] = part(width - 2 * edge, gap, ZONES[zone].across);
    const [y, h] = part(height - 2 * edge, gap, ZONES[zone].down);
    return Qt.rect(edge + x, edge + y, w, h);
}
