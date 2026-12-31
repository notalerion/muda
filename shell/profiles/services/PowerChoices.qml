// SPDX-License-Identifier: GPL-3.0-or-later
// What the power pages of all styles say and offer the same way: times in words, how long to stay awake, when to save.
// New: looked at power.qml, which knows the values but not the words.
import QtQuick
import Caelestia.I18n

QtObject {
    id: root

    required property var power

    readonly property var awake: [
        { text: Tr.tr("Off"), value: -1 },
        { text: Tr.tr("30 minutes"), value: 30 },
        { text: Tr.tr("1 hour"), value: 60 },
        { text: Tr.tr("2 hours"), value: 120 },
        { text: Tr.tr("Until I turn it off"), value: 0 }
    ]
    readonly property var awakeNow: !root.power.awake ? -1 : root.power.awakeByHand && !root.power.awakeUntil ? 0 : null
    readonly property string awakeEnd: root.power.awakeUntil > 0 ? Tr.tr("Until %1").arg(new Date(root.power.awakeUntil).toLocaleTimeString(Qt.locale(), Locale.ShortFormat)) : ""
    readonly property string awakeText: root.awakeEnd || Tr.tr("While %1 runs").arg(root.power.awakeProgram)
    readonly property var floor: [10, 15, 20, 30, 50].map(n => ({ text: `${n}%`, value: n }))
    readonly property var programs: root.power.openPrograms.filter(n => !root.power.awakePrograms.includes(n)).map(n => ({ text: n, value: n }))
    readonly property var saver: [
        { text: Tr.tr("Never"), value: 0 },
        ...[10, 20, 30, 40, 50].map(n => ({ text: `${n}%`, value: n })),
        { text: Tr.tr("When unplugged"), value: 100 }
    ]

    function addProgram(name: string): void {
        root.power.setAwake("programs", [...root.power.awakePrograms, name].join(","));
    }

    function span(seconds: real): string {
        const minutes = Math.round(seconds / 60);
        if (minutes === 1)
            return Tr.tr("1 minute");
        if (minutes < 60)
            return Tr.tr("%1 minutes").arg(minutes);
        return minutes === 60 ? Tr.tr("1 hour") : Tr.tr("%1 hours").arg(Math.round(minutes / 6) / 10);
    }

    function remaining(seconds: real): string {
        const minutes = Math.round(seconds / 60);
        return minutes < 60 ? root.span(seconds) : Tr.tr("%1 hr %2 min").arg(Math.floor(minutes / 60)).arg(minutes % 60);
    }
}
