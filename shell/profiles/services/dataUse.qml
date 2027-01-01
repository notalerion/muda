// SPDX-License-Identifier: GPL-3.0-or-later
// How much came and went over each network in the last 30 days, from the counters the kernel keeps for each card
// New: looked at vnstat (a daemon with a clock, knows cards but no networks) and the statistics of NetworkManager (a clock too)
import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import Caelestia.Services
import qs.services
import qs.utils

Scope {
    id: root

    readonly property int keptDays: 30
    property int span: root.keptDays
    readonly property var spans: [{ text: Tr.tr("Today"), value: 1 }, { text: Tr.tr("Last 7 days"), value: 7 }, { text: Tr.tr("Last 30 days"), value: root.keptDays }]

    readonly property var signs: ({ wifi: "wifi", ethernet: "lan", gsm: "smartphone", cdma: "smartphone", bt: "bluetooth" })
    // Our own hotspot: the way out has counted it already
    readonly property string nobody: "-"

    // Real cards only: what a tunnel, a bridge or a container carries goes through one of them and is counted there
    readonly property var cards: Object.entries(Nmcli.deviceInfo).filter(([, d]) => d.type in root.signs && !d.software).map(([id, d]) => ({
                id: id,
                iface: d.iface,
                kind: d.type,
                name: d.connection,
                owner: d.state !== 100 ? "" : d.connection === Nmcli.hotspotName ? root.nobody : d.uuid
            }))

    property bool clearing: false

    readonly property var days: kept.values.days ?? ({})
    readonly property bool empty: Object.keys(root.days).length === 0

    function dayOf(date: date): string {
        return Qt.formatDate(date, "yyyy-MM-dd");
    }

    function firstDay(many: int): string {
        const now = new Date();
        return root.dayOf(new Date(now.getFullYear(), now.getMonth(), now.getDate() - many + 1));
    }

    function look(): void {
        counters.reload();
    }

    function clear(): void {
        root.clearing = true;
        kept.change({ days: {}, names: {} });
        root.look();
    }

    // { card: [received, sent] }
    function parsed(text: string): var {
        return text.split("\n").slice(2).reduce((out, line) => {
            const [card, numbers] = line.split(/:(.*)/);
            const fields = (numbers ?? "").trim().split(/\s+/).map(Number);
            return fields.length > 8 ? Object.assign(out, { [card.trim()]: [fields[0], fields[8]] }) : out;
        }, {});
    }

    // A counter that is lower than before began again with its card
    function since(mark: var, now: var): var {
        return mark && now[0] >= mark.at[0] && now[1] >= mark.at[1] ? [now[0] - mark.at[0], now[1] - mark.at[1]] : now;
    }

    function count(now: var): void {
        const old = kept.values, boot = bootId.text().trim(), begins = root.clearing || old.boot === undefined;
        const before = old.boot === boot ? old.marks ?? {} : {};
        const marks = Object.keys(before).filter(card => card in now).reduce((out, card) => Object.assign(out, { [card]: before[card] }), {});
        const day = old.boot === boot && old.time ? root.dayOf(new Date(old.time)) : root.dayOf(new Date());
        const oldest = root.firstDay(root.keptDays);
        const days = Object.keys(old.days ?? {}).filter(d => d >= oldest).reduce((out, d) => Object.assign(out, { [d]: old.days[d] }), {});
        const names = Object.assign({}, old.names);

        for (const card of root.cards) {
            const key = card.id in now ? card.id : card.iface;
            if (!(key in now))
                continue;
            const went = begins ? [0, 0] : root.since(marks[key], now[key]);
            const owner = marks[key]?.owner || card.owner;
            if (owner !== "" && owner !== root.nobody && went[0] + went[1] > 0) {
                const sum = days[day]?.[owner] ?? [0, 0];
                days[day] = Object.assign({}, days[day], { [owner]: [sum[0] + went[0], sum[1] + went[1]] });
            }
            if (card.owner !== "" && card.owner !== root.nobody)
                names[card.owner] = { name: card.name, kind: card.kind };
            marks[key] = { at: now[key], owner: card.owner };
        }

        const used = new Set([].concat(...Object.values(days).map(sums => Object.keys(sums)), Object.values(marks).map(mark => mark.owner)));
        root.clearing = false;
        kept.change({
            boot: boot,
            time: Date.now(),
            since: begins ? Date.now() : old.since,
            marks: marks,
            days: days,
            names: Object.keys(names).filter(id => used.has(id)).reduce((out, id) => Object.assign(out, { [id]: names[id] }), {})
        });
    }

    onCardsChanged: {
        const marks = kept.values.marks ?? {};
        if (root.cards.some(card => (marks[card.id] ?? marks[card.iface])?.owner !== card.owner))
            root.look();
    }

    // The clock of the bar, which goes on anyway: no more than an hour is lost when the power fails
    readonly property int hour: Time.hours
    onHourChanged: root.look()

    Connections {
        target: SessionManager

        function onAboutToSleep(): void {
            root.look();
        }
    }

    Connections {
        target: Leaving

        function onStateChanged(): void {
            if (Leaving.state === "closing" || Leaving.state === "going")
                root.look();
        }
    }

    // [{ name, sign, text, detail }], the largest first; two profiles of one network stand together
    readonly property var networks: {
        const oldest = root.firstDay(root.span), names = kept.values.names ?? {}, byName = {};
        for (const [day, sums] of Object.entries(root.days)) {
            if (day < oldest)
                continue;
            for (const [id, [received, sent]] of Object.entries(sums)) {
                const kind = names[id]?.kind ?? "", name = names[id]?.name || Tr.tr("Unknown network"), key = `${kind} ${name}`;
                const sum = byName[key] ?? { name: name, sign: root.signs[kind] ?? "lan", received: 0, sent: 0 };
                byName[key] = Object.assign({}, sum, { received: sum.received + received, sent: sum.sent + sent });
            }
        }
        return Object.values(byName).sort((a, b) => b.received + b.sent - a.received - a.sent).map(n => ({
                    name: n.name,
                    sign: n.sign,
                    text: Units.formatBytes(n.received + n.sent),
                    detail: Tr.tr("Received %1, sent %2").arg(Units.formatBytes(n.received)).arg(Units.formatBytes(n.sent))
                }));
    }

    readonly property string note: {
        const start = kept.values.since ? new Date(kept.values.since) : null;
        const short = start && root.dayOf(start) > root.firstDay(root.span) ? Tr.tr("Counted since %1.").arg(Tr.formatDateTime(start, "d MMMM")) : "";
        return [root.networks.length === 0 ? Tr.tr("Nothing yet.") : "", short, Tr.tr("All that went over the network counts, also between computers at home. What a VPN carries counts for the network it runs over. Kept for 30 days, on this computer only.")].filter(Boolean).join(" ");
    }

    FileView {
        id: bootId

        path: "/proc/sys/kernel/random/boot_id"
        blockLoading: true
    }

    FileView {
        id: counters

        path: "/proc/net/dev"
        printErrors: false
        onLoaded: {
            if (kept.settled && root.cards.length > 0)
                root.count(root.parsed(text()));
        }
    }

    Kept {
        id: kept

        name: "data-use"
        onSettledChanged: root.look()
    }
}
