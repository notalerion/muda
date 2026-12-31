// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Units.formatBytes (goes by a choice of default) and Qt's formattedDataSize (says GiB or steps of 1000).
.pragma library

const STEP = 1024;
const UNITS = ["KB", "MB", "GB", "TB", "PB"];

function words(bytes) {
    if (!(bytes >= STEP))
        return `${Math.round(bytes) || 0} B`;
    let amount = bytes;
    let unit = -1;
    while (amount >= 1000 && unit < UNITS.length - 1) {
        amount /= STEP;
        unit++;
    }
    const digits = amount >= 100 ? 0 : amount >= 10 ? 1 : 2;
    const cut = Math.floor(amount * 10 ** digits) / 10 ** digits;
    return `${cut.toLocaleString(Qt.locale(), "f", digits)} ${UNITS[unit]}`;
}

function wordsOrNone(bytes) {
    return bytes > 0 ? words(bytes) : "";
}
