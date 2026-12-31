// SPDX-License-Identifier: GPL-3.0-or-later
// From: hardware.qml. Values only: curves of fans as [[degrees, percent]], and a colour between two
.pragma library

const STRONG_CURVE = [[30, 25], [45, 35], [55, 50], [62, 62], [70, 78], [78, 92], [85, 100], [95, 100]];

function same(a, b) {
    return JSON.stringify(a) === JSON.stringify(b);
}

function between(low, high, at) {
    return low[1] + (high[1] - low[1]) * (at - low[0]) / (high[0] - low[0]);
}

function least(points, index, floor) {
    const until = index + 1 < points.length ? points[index + 1][0] : 100;
    if (floor.length === 0 || until < floor[0][0])
        return 0;
    const above = floor.findIndex(f => until < f[0]);
    return above < 0 ? 100 : Math.ceil(between(floor[above - 1], floor[above], until));
}

function safe(points, floor) {
    let before = 0;
    return points.map((p, i) => [p[0], before = Math.max(before, least(points, i, floor), Math.min(100, Math.round(p[1])))]);
}

// In linear light, or the middle gets muddy
function mixed(from, to, part) {
    const line = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
    const back = v => v <= 0.0031308 ? 12.92 * v : 1.055 * Math.pow(v, 1 / 2.4) - 0.055;
    const a = Qt.color(from), b = Qt.color(to);
    const mix = (x, y) => back(line(x) + (line(y) - line(x)) * part);
    return Qt.rgba(mix(a.r, b.r), mix(a.g, b.g), mix(a.b, b.b), 1).toString();
}
