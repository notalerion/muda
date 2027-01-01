// SPDX-License-Identifier: GPL-3.0-or-later
// Lines that shiver for a moment every few seconds, as in drawings made frame by frame
import QtQuick

Timer {
    required property var w
    readonly property bool moves: w.live && Number(w.services.system?.motionScale ?? 1) > 0
    property int pause: 16000
    property int left: 0
    property int step: 0

    running: moves
    repeat: true
    interval: left > 0 ? 130 : pause
    onTriggered: {
        left = left > 0 ? left - 1 : 6;
        step = left % 3;
    }
}
