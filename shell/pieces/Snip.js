// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/screenshot/{windows/WRegionSelectionPanel,nothing/Aim}.qml, where each had its own
// Areas of a screen that somebody marks, for the panels that take a picture. Values in, rectangles out.
.pragma library

const NONE = Qt.rect(0, 0, 0, 0);

function clamp(value, most) {
    return Math.max(0, Math.min(most, value));
}

function inside(point, size) {
    return Qt.point(clamp(point.x, size.width), clamp(point.y, size.height));
}

function between(a, b) {
    return Qt.rect(Math.min(a.x, b.x), Math.min(a.y, b.y), Math.abs(a.x - b.x), Math.abs(a.y - b.y));
}

function around(points) {
    const xs = points.map(p => p.x), ys = points.map(p => p.y);
    const x = Math.floor(Math.min(...xs)), y = Math.floor(Math.min(...ys));
    return Qt.rect(x, y, Math.ceil(Math.max(...xs)) - x, Math.ceil(Math.max(...ys)) - y);
}

function has(area, x, y) {
    return x >= area.x && x < area.x + area.width && y >= area.y && y < area.y + area.height;
}

function scaled(area, by) {
    return Qt.rect(area.x * by, area.y * by, area.width * by, area.height * by);
}

function rounded(area) {
    return Qt.rect(Math.round(area.x), Math.round(area.y), Math.round(area.width), Math.round(area.height));
}

function onDesktop(area, screen) {
    return rounded(Qt.rect(screen.x + area.x, screen.y + area.y, area.width, area.height));
}

function placeBeside(area, size, room, gap) {
    const x = Math.max(gap, Math.min(area.x, room.width - size.width - gap));
    const y = Math.max(gap, Math.min(area.y, room.height - size.height - gap));
    const right = area.x + area.width + gap, left = area.x - size.width - gap;
    const below = area.y + area.height + gap, above = area.y - size.height - gap;
    if (right + size.width + gap <= room.width)
        return Qt.point(right, y);
    if (left >= gap)
        return Qt.point(left, y);
    if (below + size.height + gap <= room.height)
        return Qt.point(x, below);
    return above >= gap ? Qt.point(x, above) : null;
}

function windowsOn(wm, screen) {
    const desktop = wm.activeWorkspaceFor(screen.name);
    return wm.toplevels
        .filter(w => !w.isMinimized && w.monitor === screen.name && Number(w.workspaceId) === desktop)
        .sort((a, b) => Boolean(b.floating) - Boolean(a.floating))
        .map(w => between(inside(Qt.point(w.x - screen.x, w.y - screen.y), screen), inside(Qt.point(w.x + w.width - screen.x, w.y + w.height - screen.y), screen)))
        .filter(area => area.width > 0 && area.height > 0);
}
