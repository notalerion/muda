// SPDX-License-Identifier: GPL-3.0-or-later
// The time now, renewed on the minute while `live`
import QtQuick

Timer {
    property bool live: false
    property date date: new Date()

    running: live
    triggeredOnStart: true
    repeat: true
    interval: 60000 - Date.now() % 60000 + 30
    onTriggered: {
        date = new Date();
        interval = 60000 - Date.now() % 60000 + 30;
    }
}
