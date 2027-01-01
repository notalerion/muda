// SPDX-License-Identifier: GPL-3.0-or-later
// What the power pages of all styles say and offer the same way: times in words, how long to stay awake, when to save.
// New: looked at shell/services/Power.qml, which knows the values but not the words.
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
    readonly property string awakeEnd: root.power.awakeUntil > 0 ? Tr.tr("Until %1").arg(root.power.clock?.time(new Date(root.power.awakeUntil)) ?? "") : ""
    readonly property string awakeText: root.awakeEnd || Tr.tr("While %1 runs").arg(root.power.awakeProgram)
    // Who keeps it awake now, in words from outside: show as plain text. act: what lets it sleep all the same, "" where nothing harmless does
    readonly property var holders: root.power.awakeReasons.map(r => ({
        text: r.kind === "user" ? Tr.tr("You, with Keep awake") : r.name || (r.kind === "window" ? Tr.tr("A window on this screen") : Tr.tr("Unknown app")),
        sub: [
            r.passed ? Tr.tr("May sleep all the same") : r.kind === "media" ? Tr.tr("Playing") : "",
            r.detail,
            r.since > 0 ? Tr.tr("Since %1").arg(root.sinceText(r.since)) : ""
        ].filter(Boolean).join(" · "),
        act: r.kind === "later" ? Tr.tr("Turn off") : r.player ? Tr.tr("Pause") : r.cookie === 0 ? "" : r.passed ? Tr.tr("Keep awake") : Tr.tr("Sleep all the same"),
        run: () => r.kind === "later" ? root.power.later.cancel() : r.player ? r.player.pause() : root.power.passOver(r.cookie, !r.passed)
    }))
    readonly property var floor: [10, 15, 20, 30, 50].map(n => ({ text: `${n}%`, value: n }))
    readonly property var programs: root.power.openPrograms.filter(n => !root.power.awakePrograms.includes(n)).map(n => ({ text: n, value: n }))
    readonly property var saver: [
        { text: Tr.tr("Never"), value: 0 },
        ...[10, 20, 30, 40, 50].map(n => ({ text: `${n}%`, value: n })),
        { text: Tr.tr("When unplugged"), value: 100 }
    ]

    readonly property var modes: [
        { text: Tr.tr("Saver"), value: "power-saver" },
        { text: Tr.tr("Balanced"), value: "balanced" },
        ...(root.power.hasPerformanceProfile ? [{ text: Tr.tr("Performance"), value: "performance" }] : [])
    ]
    readonly property var times: [60, 120, 180, 300, 600, 900, 1200, 1500, 1800, 2700, 3600, 7200, 10800, 14400, 18000, 0].map(s => ({ text: s > 0 ? root.span(s) : Tr.tr("Never"), value: s }))
    readonly property var steps: [
        { key: "dim", text: Tr.tr("Dim the screen") },
        { key: "lock", text: Tr.tr("Lock") },
        { key: "screenOff", text: Tr.tr("Screen off") },
        ...(root.power.canSuspend ? [{ key: "sleep", text: Tr.tr("Sleep") }] : []),
        ...(root.power.canHibernate ? [{ key: "hibernate", text: Tr.tr("Hibernate") }] : [])
    ]
    readonly property var buttons: [
        { key: "powerButton", text: Tr.tr("Power button"), sub: "" },
        { key: "sleepButton", text: Tr.tr("Sleep button"), sub: "" },
        ...(root.power.hasLid ? [{ key: "lidClosed", text: Tr.tr("Closing the lid"), sub: Tr.tr("Does nothing while another screen is connected") }] : [])
    ]
    readonly property var actions: [
        { text: Tr.tr("Do nothing"), value: "nothing" },
        { text: Tr.tr("Screen off"), value: "screenOff" },
        { text: Tr.tr("Lock"), value: "lock" },
        ...(root.power.canSuspend ? [{ text: Tr.tr("Sleep"), value: "sleep" }] : []),
        ...(root.power.canHibernate ? [{ text: Tr.tr("Hibernate"), value: "hibernate" }] : []),
        { text: Tr.tr("Shut down"), value: "shutdown" }
    ]

    function actionText(action: string): string {
        return action === "sleep" ? Tr.tr("Sleep") : Tr.tr("Hibernate");
    }

    function sinceText(ms: real): string {
        const then = new Date(ms);
        const time = root.power.clock?.time(then) ?? "";
        return then.toDateString() === new Date().toDateString() ? time : `${then.toLocaleDateString(Qt.locale(), Locale.ShortFormat)} ${time}`;
    }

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
