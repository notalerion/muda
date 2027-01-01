// SPDX-License-Identifier: GPL-3.0-or-later
// Which program emptied the battery, and the charge of the last day; counted at each percent lost, without a clock of its own
// New: looked at the history of UPower (the charge, not the programs, and nobody can clear it), powertop and batterystats (need root)
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import Caelestia.I18n
import qs.services
import qs.utils
import "../../services/reserve.js" as Shown

Scope {
    id: root

    required property var apps
    required property var clock
    required property var choices
    // Of services.brightness: the built-in screen, or null
    required property var panel

    readonly property bool available: Charge.hasBattery
    readonly property bool ready: root.available && kept.settled
    readonly property bool counting: root.ready && UPower.onBattery
    readonly property int step: Math.floor(Charge.percent)

    readonly property int day: 86400
    readonly property int week: 7 * root.day
    readonly property int slots: 96
    readonly property real leastShare: 0.01

    property string span: "day"
    readonly property var spans: [{ text: Tr.tr("Last 24 hours"), value: "day" }, { text: Tr.tr("Last 7 days"), value: "week" }]

    property real countedTo: -1
    property real uncounted: 0

    readonly property var points: Array.isArray(kept.values.points) ? kept.values.points : []
    readonly property var hours: kept.values.hours ?? ({})
    readonly property bool empty: root.points.length === 0 && Object.keys(root.hours).length === 0

    function now(): int {
        return Math.floor(Date.now() / 1000);
    }

    // The end of the curve and of the list: both, and the times under the pointer, count from the same moment
    property int seenAt: root.now()

    function refresh(): void {
        root.seenAt = root.now();
    }

    onPointsChanged: root.refresh()
    onHoursChanged: root.refresh()

    function mark(): void {
        if (!root.ready || Charge.percent <= 0)
            return;
        const last = root.points[root.points.length - 1], cable = root.counting ? 0 : 1;
        if (last && last[1] === root.step && last[2] === cable)
            return;
        const old = root.now() - root.day, inSight = root.points.findIndex(p => p[0] >= old);
        const recent = inSight < 0 ? root.points.slice(-1) : root.points.slice(Math.max(0, inSight - 1));
        kept.change({ points: [...recent, [root.now(), root.step, cable]] });
    }

    function look(): void {
        if (root.countedTo < 0)
            return;
        root.uncounted += Math.max(0, root.countedTo - Charge.percent);
        root.countedTo = Charge.percent;
        Notifs.shortage.ask("look");
    }

    onStepChanged: {
        root.mark();
        if (root.counting && root.step < Math.floor(root.countedTo))
            root.look();
    }
    onCountingChanged: {
        root.mark();
        if (root.counting) {
            root.countedTo = Charge.percent;
            Notifs.shortage.ask("begin");
        } else {
            root.look();
            root.countedTo = -1;
        }
    }
    onReadyChanged: root.mark()

    Connections {
        target: Notifs.shortage

        function onWorked(said: var): void {
            const lost = root.uncounted;
            root.uncounted = 0;
            if (lost > 0)
                root.add(root.divided(lost, said));
        }
    }

    // Watts of a usual panel with 14 inches (302 x 188 mm), dark to full light: an estimate, nothing tells the real ones
    function panelWatts(): real {
        const level = root.panel?.brightness ?? NaN, screen = root.panel?.modelData ?? null;
        if (!Power.screensOn || !isFinite(level) || !(screen?.physicalPixelDensity > 0))
            return 0;
        const area = screen.width * screen.height / Math.pow(screen.physicalPixelDensity, 2);
        return area / (302 * 188) * (0.7 + 2.8 * level);
    }

    function divided(lost: real, said: var): var {
        const device = Charge.device, percentOf = (watts, seconds) => device.energyCapacity > 0 ? watts * seconds / 36 / device.energyCapacity : 0;
        const running = percentOf(Math.abs(device.changeRate), said.awake);
        const awake = said.asleep < 60 ? lost : running > 0 ? Math.min(lost, running) : lost * said.awake / (said.awake + said.asleep);
        const panel = Math.min(awake * 0.8, percentOf(root.panelWatts(), said.awake));
        const programs = Object.entries(said.programs), all = programs.reduce((sum, [, load]) => sum + load, 0);
        const out = { "@asleep": lost - awake, "@screen": panel };
        if (all > 0)
            programs.forEach(([name, load]) => out[name] = (awake - panel) * load / all);
        else
            out["@desktop"] = awake - panel;
        return out;
    }

    function add(used: var): void {
        const hour = String(Math.floor(root.now() / 3600)), oldest = (root.now() - root.week) / 3600;
        const hours = Object.keys(root.hours).filter(h => Number(h) >= oldest).reduce((out, h) => Object.assign(out, { [h]: root.hours[h] }), {});
        const sums = Object.assign({}, hours[hour]);
        for (const [name, part] of Object.entries(used)) {
            const sum = Math.round(((sums[name] ?? 0) + part) * 10000) / 10000;
            if (sum > 0)
                sums[name] = sum;
        }
        hours[hour] = sums;
        kept.change({ hours: hours });
    }

    function clear(): void {
        root.uncounted = 0;
        kept.put({});
        root.mark();
    }

    // The list

    function told(name: string): var {
        switch (name) {
        case "@screen":
            return { name: Tr.tr("Screen"), sign: "monitor", picture: "" };
        case "@desktop":
            return { name: Tr.tr("The desktop itself"), sign: "web_asset", picture: "" };
        case "@system":
            return { name: Tr.tr("The system"), sign: "settings", picture: "" };
        case "@asleep":
            return { name: Tr.tr("While asleep"), sign: "schedule", picture: "" };
        case "@rest":
            return { name: Tr.tr("Everything else"), sign: "apps", picture: "" };
        }
        return { name: root.apps.identity(name).name || name, sign: "", picture: root.apps.iconFor(name) };
    }

    // [{ name, sign, picture, share, text }], the largest first; what is under one percent stands together at the end
    readonly property var programs: {
        const oldest = (root.seenAt - (root.span === "week" ? root.week : root.day)) / 3600, byName = {};
        for (const [hour, sums] of Object.entries(root.hours)) {
            if (Number(hour) < oldest)
                continue;
            for (const [id, part] of Object.entries(sums)) {
                const it = root.told(id);
                byName[it.name] = Object.assign({}, it, { used: (byName[it.name]?.used ?? 0) + part });
            }
        }
        const found = Object.values(byName), all = found.reduce((sum, p) => sum + p.used, 0);
        if (all <= 0)
            return [];
        const small = found.filter(p => p.used / all < root.leastShare), rest = small.reduce((sum, p) => sum + p.used, 0);
        const large = found.filter(p => p.used / all >= root.leastShare).sort((a, b) => b.used - a.used);
        const shown = rest > 0 ? [...large, Object.assign(root.told("@rest"), { used: rest })] : large;
        return shown.map(p => Object.assign(p, { share: p.used / all, text: p.used / all < root.leastShare ? Tr.tr("under 1%") : `${Math.round(p.used / all * 100)}%` }));
    }

    readonly property string note: root.programs.length === 0 ? Tr.tr("Nothing yet. It is counted while the computer runs on its battery.") : Tr.tr("An estimate from the time on the processor and the graphics card, and from the size and light of the screen. Kept for a week, on this computer only.")

    // The curve, as services.diagnostics gives its own: values, top, lines, reading

    readonly property var values: {
        const points = root.points, end = root.seenAt, out = [];
        let at = 0;
        for (let i = 0; i < root.slots; i++) {
            const time = end - root.day * (1 - (i + 1) / root.slots);
            while (at < points.length && points[at][0] <= time)
                at++;
            const before = points[at - 1], after = points[at];
            if (!before) {
                out.push(null);
                continue;
            }
            const part = after ? (time - before[0]) / (after[0] - before[0]) : 0;
            const real = before[1] + (after ? (after[1] - before[1]) * part : 0);
            out.push([Reserve.enabled ? Shown.shown(real, Reserve.held) : real, before[2]]);
        }
        return out;
    }

    // [{ from, to }], 0 to 1: the times on the cable
    readonly property var bands: root.values.reduce((out, value, i) => {
        if (!value?.[1])
            return out;
        const last = out[out.length - 1], from = i / root.slots, to = (i + 1) / root.slots;
        return last && last.to === from ? [...out.slice(0, -1), { from: last.from, to: to }] : [...out, { from: from, to: to }];
    }, [])

    function top(which: int): real {
        return 100;
    }

    function lines(which: int, width: real, height: real): var {
        const line = [];
        root.values.forEach((value, i) => {
            if (value)
                line.push(Qt.point((i + 1) / root.slots * width, height - 1 - value[which] / 100 * (height - 2)));
        });
        return line.length > 1 ? [line] : [];
    }

    // What the pointer is on, 0 to 1; without a pointer (-1) how long it was on the cable
    function reading(which: int, at: real): string {
        if (at < 0) {
            const plugged = root.values.filter(value => value?.[1]).length * root.day / root.slots;
            return plugged > 0 ? Tr.tr("Plugged in for %1").arg(root.choices.span(plugged)) : "";
        }
        const i = Math.max(0, Math.min(root.slots - 1, Math.floor(at * root.slots))), value = root.values[i];
        const time = root.clock.time(new Date((root.seenAt - root.day * (1 - (i + 1) / root.slots)) * 1000));
        return [time, value ? `${Math.round(value[which])}%` : Tr.tr("not known"), value?.[1] ? Tr.tr("plugged in") : ""].filter(Boolean).join("  ");
    }

    Kept {
        id: kept

        name: "battery-use"
    }
}
