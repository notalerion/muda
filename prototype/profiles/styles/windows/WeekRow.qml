// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

RowLayout {
    id: root

    required property date date
    property var locale: Qt.locale()
    property date todayDate: Looks.services?.clock?.date ?? new Date()

    property list<var> model: {
        const firstDay = root.locale?.firstDayOfWeek ?? 1;
        const firstDayOfWeek = DateUtils.getFirstDayOfWeek(root.date, firstDay);
        const weekDates = [];
        for (let i = 0; i < 7; i++) {
            const dayDate = new Date(firstDayOfWeek);
            dayDate.setDate(firstDayOfWeek.getDate() + i);
            weekDates.push({
                date: dayDate,
                day: dayDate.getDate(),
                month: dayDate.getMonth() + 1,
                year: dayDate.getFullYear(),
                today: DateUtils.sameDate(dayDate, root.todayDate)
            });
        }
        return weekDates;
    }

    property Component delegate: Text {
        required property var model

        text: String(model.day)
    }

    Repeater {
        model: root.model
        delegate: root.delegate
    }
}
