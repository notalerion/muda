.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at changesAround in nightLight.js (every day the same, knows the sun) and at next in modules/widgets/engine/Alarms.qml (a moment, no end)

// plan: { on, from, to: minutes of the day, days: 0 is Sunday }. A time over midnight belongs to the day it begins.
// next: when that changes, 0 for never
function stand(plan, now) {
    const today = new Date(now);
    const day = i => new Date(today.getFullYear(), today.getMonth(), today.getDate() + i);
    const at = (i, minute) => new Date(today.getFullYear(), today.getMonth(), today.getDate() + i, 0, minute).getTime();
    const overMidnight = plan.to <= plan.from ? 1 : 0;
    const spans = [-1, 0, 1, 2, 3, 4, 5, 6, 7]
        .filter(i => plan.on && plan.days.includes(day(i).getDay()))
        .map(i => ({ begins: at(i, plan.from), ends: at(i + overMidnight, plan.to) }));
    const span = spans.find(s => s.ends > now);
    if (!span)
        return { on: false, next: 0 };
    return span.begins <= now ? { on: true, next: span.ends } : { on: false, next: span.begins };
}
