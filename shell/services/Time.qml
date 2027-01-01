pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.services

Singleton {
    id: root

    property alias enabled: clock.enabled
    readonly property bool showSeconds: Power.screensOn && !SessionManager.locked && Screens.screens.some(s => {
        const cfg = GlobalConfig.forScreen(s.name);
        const comps = ShellState.componentsFor(s);
        if (cfg.bar.clock.showSeconds && cfg.bar.entries.values.some(e => e.id === "clock" && e.enabled)) {
            const bar = comps?.bar;
            if (bar && (bar.shouldBeVisible || bar.visible))
                return true;
        }
        if (cfg.dashboard.enabled && cfg.dashboard.showDashboard && cfg.dashboard.showClockSeconds) {
            const state = ShellState.forScreen(s);
            const dash = comps?.panels?.dashboard;
            if (state?.dashboard || dash?.visible)
                return true;
        }
        return false;
    })
    readonly property date date: clock.date
    readonly property int hours: clock.hours
    readonly property int minutes: clock.minutes
    readonly property int seconds: clock.seconds

    readonly property string timeStr: format(Units.twelveHourClock ? "hh:mm:A" : "hh:mm")
    readonly property list<string> timeComponents: timeStr.split(":")
    readonly property string hourStr: timeComponents[0] ?? ""
    readonly property string minuteStr: timeComponents[1] ?? ""
    readonly property string amPmStr: timeComponents[2] ?? ""

    function format(fmt: string): string {
        return Tr.formatDateTime(clock.date, fmt);
    }

    SystemClock {
        id: clock

        precision: root.showSeconds ? SystemClock.Seconds : SystemClock.Minutes
    }
}
