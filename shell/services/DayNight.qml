// SPDX-License-Identifier: GPL-3.0-or-later
// Wallpapers that follow the sun. A file NAME-day.EXT with a NAME-night.EXT beside it is one wallpaper: whichever of the two
// was chosen, the one of the hour is shown. NAME-day-tall.EXT and NAME-night-tall.EXT, if there, go to screens turned upright.
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Scheme

Singleton {
    id: root

    // Sun times of the place of the weather; from 7 to 19 without them
    readonly property bool day: {
        const now = clock.date;
        const at = (text, hour) => {
            const time = new Date(text ?? "");
            return isNaN(time) ? hour * 60 : time.getHours() * 60 + time.getMinutes();
        };
        const minute = now.getHours() * 60 + now.getMinutes();
        return minute >= at(Weather.cc?.sunrise, 7) && minute < at(Weather.cc?.sunset, 19);
    }
    readonly property var pattern: /^(.*)-(day|night)(-tall)?(\.\w+)$/
    // Files of the pairs in use that are really there
    property list<string> there: []
    readonly property var chosen: [Wallpapers.current, ...Object.values(Wallpapers.screenWallpapers)].filter(p => root.pattern.test(p))

    function pick(path: string, tall: bool): string {
        const parts = root.pattern.exec(path);
        if (!parts)
            return path;
        const base = `${parts[1]}-${root.day ? "day" : "night"}`;
        return [tall ? `${base}-tall${parts[4]}` : "", `${base}${parts[4]}`].find(p => root.there.includes(p)) ?? path;
    }

    function look(): void {
        const files = root.chosen.map(p => root.pattern.exec(p)).reduce((all, m) => all.concat(["day", "night", "day-tall", "night-tall"].map(k => `${m[1]}-${k}${m[4]}`)), []);
        if (!files.length)
            return;
        finder.exec(["find", ...files, "-maxdepth", "0", "-print0"]);
    }

    onChosenChanged: look()
    Component.onCompleted: look()

    SystemClock {
        id: clock

        enabled: root.chosen.length > 0
        precision: SystemClock.Minutes
    }

    Process {
        id: finder

        stdout: StdioCollector {
            onStreamFinished: root.there = text.split("\0").filter(f => f)
        }
    }
}
