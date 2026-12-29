// SPDX-License-Identifier: GPL-3.0-or-later
pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.utils

// Keep awake in words, for the parts of the default style
Singleton {
    readonly property string status: {
        if (Power.awakeUntil > 0)
            return Tr.tr("Until %1, %2 left").arg(Tr.formatDateTime(new Date(Power.awakeUntil), Units.twelveHourClock ? "hh:mm a" : "hh:mm")).arg(left);
        if (Power.byHand)
            return Tr.tr("Until you turn it off");
        if (Power.awakeProgram !== "")
            return Tr.tr("While %1 runs").arg(Power.awakeProgram);
        if (Power.tooLow)
            return Tr.tr("Not at this battery level");
        // What happens without it: with no time set anywhere, turning it on would change nothing
        return Power.times.some(t => Power.plan[t] > 0) ? Tr.tr("Off: rests when unused") : Tr.tr("Already always on");
    }
    // "42m", "1:05", "" without an end
    readonly property string left: {
        const m = Power.awakeMinutes;
        return m < 0 ? "" : m < 60 ? `${m}m` : `${Math.floor(m / 60)}:${String(m % 60).padStart(2, "0")}`;
    }
    readonly property var times: [
        {
            text: Tr.tr("30 min"),
            value: 30
        },
        {
            text: Tr.tr("1 hour"),
            value: 60
        },
        {
            text: Tr.tr("2 hours"),
            value: 120
        },
        {
            text: Tr.tr("4 hours"),
            value: 240
        },
        {
            text: Tr.tr("Always"),
            value: 0
        }
    ]
}
