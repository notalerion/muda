// SPDX-License-Identifier: GPL-3.0-or-later
// From: Dates.qml
// How far two dates are apart, in days and in the largest parts
.pragma library

const dayOf = date => Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()) / 864e5;

function sameDayOrLastAfter(date, months) {
    const last = new Date(date.getFullYear(), date.getMonth() + months + 1, 0).getDate();
    return Date.UTC(date.getFullYear(), date.getMonth() + months, Math.min(date.getDate(), last)) / 864e5;
}

function between(one, other) {
    const [a, b] = one < other ? [one, other] : [other, one];
    const calendar = (b.getFullYear() - a.getFullYear()) * 12 + b.getMonth() - a.getMonth();
    const months = sameDayOrLastAfter(a, calendar) > dayOf(b) ? calendar - 1 : calendar;
    const rest = Math.round(dayOf(b) - sameDayOrLastAfter(a, months));
    return { days: Math.round(dayOf(b) - dayOf(a)), parts: [Math.floor(months / 12), months % 12, Math.floor(rest / 7), rest % 7] };
}
