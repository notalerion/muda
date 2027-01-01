// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Qt's MonthGrid, see Days.js
import QtQuick
import "Days.js" as Days

QtObject {
    id: root

    property date now: new Date()
    property var locale: Qt.locale()
    property int first: Qt.locale().firstDayOfWeek % 7
    property int shift: 0

    // why: text, so that all below is worked out once a day and not with every minute of the clock
    readonly property string today: Days.key(root.now)
    readonly property date start: {
        const [y, m] = root.today.split("-").map(Number);
        return new Date(y, m - 1 + root.shift, 1, 12);
    }
    readonly property int year: root.start.getFullYear()
    readonly property int month: root.start.getMonth()
    readonly property var days: Days.month(root.year, root.month, root.first, root.today)
}
