// SPDX-License-Identifier: GPL-3.0-or-later
// The time now, renewed on the minute while `live`, or on the second
import QtQuick

Timer {
    property bool live: false
    property bool seconds: false
    property date date: new Date()
    readonly property int span: seconds ? 1000 : 60000

    function next(): int {
        return span - Date.now() % span + 30;
    }

    running: live
    triggeredOnStart: true
    repeat: true
    interval: next()
    onSpanChanged: interval = next()
    onTriggered: {
        date = new Date();
        interval = next();
    }
}
