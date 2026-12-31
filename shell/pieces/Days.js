// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Qt's MonthGrid (its today stands still after midnight) and DateUtils of end4 (weeks in milliseconds, an hour off across summer time)
// A week is a number, counted from 1970, so no hour can move it. Months from 0, weekdays from Sunday, 0.
.pragma library

const two = n => String(n).padStart(2, "0");

function clock(seconds) {
    const s = Math.max(0, Math.floor(seconds));
    return s < 3600 ? `${Math.floor(s / 60)}:${two(s % 60)}` : `${Math.floor(s / 3600)}:${two(Math.floor(s / 60) % 60)}:${two(s % 60)}`;
}

function key(date) {
    return `${date.getFullYear()}-${two(date.getMonth() + 1)}-${two(date.getDate())}`;
}

function weekWhereMonthBegins(year, month, first) {
    return Math.floor((Date.UTC(year, month, 1) / 864e5 + 4 - first) / 7);
}

// why: at noon, because in some countries the clock jumps at midnight
function week(number, first, today) {
    return [0, 1, 2, 3, 4, 5, 6].map(i => {
        const date = new Date(1970, 0, number * 7 - 3 + first + i, 12);
        const name = key(date);
        return { date, key: name, day: date.getDate(), month: date.getMonth(), year: date.getFullYear(), weekday: (first + i) % 7, now: name === today };
    });
}

// https://en.wikipedia.org/wiki/ISO_week_date
function weekOfYear(date) {
    const day = Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()) / 864e5;
    const monday = day - (day + 3) % 7;
    const thursday = monday + 3;
    return Math.floor((thursday - Date.UTC(new Date(thursday * 864e5).getUTCFullYear(), 0, 1) / 864e5) / 7) + 1;
}

function month(year, month, first, today) {
    const from = weekWhereMonthBegins(year, month, first);
    return [0, 1, 2, 3, 4, 5].reduce((all, i) => all.concat(week(from + i, first, today)), []).map(d => Object.assign(d, { own: d.month === month }));
}
