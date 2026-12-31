// SPDX-License-Identifier: GPL-3.0-or-later
// What the power pages of all styles say and offer the same way: times in words, how long to stay awake, when to save.
// Same file in shell/profiles/services and prototype/profiles/services.
// New: looked at power.qml, which knows the values but not the words.
import QtQuick

QtObject {
    id: root

    required property var power
    property var tr: text => text

    readonly property var awake: [
        { text: root.tr("Off"), value: -1 },
        { text: root.tr("30 minutes"), value: 30 },
        { text: root.tr("1 hour"), value: 60 },
        { text: root.tr("2 hours"), value: 120 },
        { text: root.tr("Until I turn it off"), value: 0 }
    ]
    readonly property var awakeNow: !root.power.awake ? -1 : root.power.awakeByHand && !root.power.awakeUntil ? 0 : null
    readonly property string awakeEnd: root.power.awakeUntil > 0 ? root.tr("Until %1").arg(new Date(root.power.awakeUntil).toLocaleTimeString(Qt.locale(), Locale.ShortFormat)) : ""
    readonly property string awakeText: root.awakeEnd || root.tr("While %1 runs").arg(root.power.awakeProgram)
    readonly property var floor: [10, 15, 20, 30, 50].map(n => ({ text: `${n}%`, value: n }))
    readonly property var programs: root.power.openPrograms.filter(n => !root.power.awakePrograms.includes(n)).map(n => ({ text: n, value: n }))
    readonly property var saver: [
        { text: root.tr("Never"), value: 0 },
        ...[10, 20, 30, 40, 50].map(n => ({ text: `${n}%`, value: n })),
        { text: root.tr("When unplugged"), value: 100 }
    ]

    function addProgram(name: string): void {
        root.power.setAwake("programs", [...root.power.awakePrograms, name].join(","));
    }

    function span(seconds: real): string {
        const minutes = Math.round(seconds / 60);
        if (minutes === 1)
            return root.tr("1 minute");
        if (minutes < 60)
            return root.tr("%1 minutes").arg(minutes);
        return minutes === 60 ? root.tr("1 hour") : root.tr("%1 hours").arg(Math.round(minutes / 6) / 10);
    }

    function remaining(seconds: real): string {
        const minutes = Math.round(seconds / 60);
        return minutes < 60 ? root.span(seconds) : root.tr("%1 hr %2 min").arg(Math.floor(minutes / 60)).arg(minutes % 60);
    }
}
