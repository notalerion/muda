// SPDX-License-Identifier: GPL-3.0-or-later
// Wallpapers that follow the sun, only those made for it: NAME-sun-day.EXT with a NAME-sun-night.EXT beside it is one
// wallpaper. Whichever was chosen, the one of the hour is shown. If they are there: NAME-sun-dusk.EXT within 40 minutes of
// sunrise and sunset, NAME-sun-special.EXT the half hour after that at evening and before it at morning, and the same
// names with -tall before the dot on screens turned upright. Any other file stays as chosen.
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Scheme

Singleton {
    id: root

    // Sun times of the place of the weather; from 7 to 19 without them
    readonly property string hour: {
        const now = clock.date;
        const at = (text, hour) => {
            const time = new Date(text ?? "");
            return isNaN(time) ? hour * 60 : time.getHours() * 60 + time.getMinutes();
        };
        const minute = now.getHours() * 60 + now.getMinutes();
        const rise = at(Weather.cc?.sunrise, 7);
        const set = at(Weather.cc?.sunset, 19);
        if (Math.abs(minute - rise) <= 40 || Math.abs(minute - set) <= 40)
            return "dusk";
        if ((minute > set && minute - set <= 75) || (minute < rise && rise - minute <= 75))
            return "special";
        return minute > rise && minute < set ? "day" : "night";
    }
    readonly property bool day: hour === "day"
    readonly property var pattern: /^(.*-sun)-(day|dusk|night|special)(-tall)?(\.\w+)$/
    // Files of the pairs in use that are really there
    property list<string> there: []
    readonly property var chosen: [Wallpapers.current, ...Object.values(Wallpapers.screenWallpapers)].filter(p => root.pattern.test(p))

    function pick(path: string, tall: bool): string {
        const parts = root.pattern.exec(path);
        if (!parts)
            return path;
        // Without a dusk or a last light of its own the night stands for it
        const names = root.hour === "day" ? ["day"] : [root.hour, "night"];
        for (const name of names) {
            const found = [tall ? "-tall" : "", ""].map(shape => `${parts[1]}-${name}${shape}${parts[4]}`).find(p => root.there.includes(p));
            if (found)
                return found;
        }
        return path;
    }

    function look(): void {
        const files = root.chosen.map(p => root.pattern.exec(p)).reduce((all, m) => all.concat(["day", "dusk", "night", "special", "day-tall", "dusk-tall", "night-tall", "special-tall"].map(k => `${m[1]}-${k}${m[4]}`)), []);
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
