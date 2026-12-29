// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma Singleton

import Quickshell

Singleton {
    id: root

    function getFirstDayOfWeek(date, firstDay) {
        const fd = firstDay === undefined ? 1 : firstDay;
        const d = new Date(date);
        const day = d.getDay();
        const diff = (day - fd + 7) % 7;
        d.setDate(d.getDate() - diff);
        return d;
    }

    function sameDate(d1, d2) {
        if (!d1 || !d2)
            return false;
        return d1.getFullYear() === d2.getFullYear() && d1.getMonth() === d2.getMonth() && d1.getDate() === d2.getDate();
    }

    function getIthDayDateOfSameWeek(date, i, firstDay) {
        const firstDayDate = root.getFirstDayOfWeek(date, firstDay === undefined ? 1 : firstDay);
        const targetDate = new Date(firstDayDate);
        targetDate.setDate(firstDayDate.getDate() + i);
        return targetDate;
    }
}
