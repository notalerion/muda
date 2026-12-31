// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Flow of Qt, which places but does not say who stands in which row.
.pragma library

function wrap(items, widthOf, gap, room) {
    const rows = [];
    let width = 0;
    for (const item of items) {
        const own = widthOf(item);
        if (rows.length > 0 && width + gap + own <= room) {
            rows[rows.length - 1].push(item);
            width += gap + own;
        } else {
            rows.push([item]);
            width = own;
        }
    }
    return rows;
}
