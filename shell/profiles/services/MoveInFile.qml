// SPDX-License-Identifier: GPL-3.0-or-later
// What a file that Muda saved brings: setups, pins, shortcuts, the list of programs and Wi-Fi. moveIn.js checks each value, moveIn.qml has the way through
// From: moveIn.qml of f97f51eb, split off
import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.utils
import "moveIn.js" as MoveIn

QtObject {
    id: root

    required property var services
    property var said: null // the event `file` of muda-core movein
    property bool withSetups: false

    readonly property var offer: root.said ? root.checked(root.said.words) : null
    readonly property var kinds: root.offer ? root.kindsOf(root.offer) : []
    readonly property var leftNames: root.offer ? [...root.offer.setups.left, ...root.offer.keys.left, ...root.offer.bar.missing, ...root.offer.start.missing] : []

    function open(said: var): void {
        root.services.shortcuts.refresh();
        if (root.services.access.pointers.length === 0)
            root.services.access.load();
        root.said = said;
    }

    function checked(words: var): var {
        const s = root.services;
        const setups = MoveIn.setups(words.setups, {
            catalog: s.widgets.engine?.catalog ?? [],
            pointers: s.access.pointers.map(p => p.id),
            ofThisPc: s.setups.ofThisPc,
            fits: s.taskbar.fits
        });
        const keys = s.shortcuts;
        const unnamed = key => (keys.users[keys.sort(key)] ?? []).some(o => !o.id);
        return {
            setups,
            worn: MoveIn.worn(words.worn, setups.list),
            bar: root.newPins(words.pins, s.apps.pinnedBar),
            start: root.newPins(words.favourites, [...GlobalConfig.launcher.favouriteApps]),
            keys: keys.list.length > 0 ? MoveIn.shortcuts(words.keys, keys.list, keys.own, keys.sort, unnamed) : { free: {}, asked: [], left: [] },
            programs: MoveIn.programs(words.programs).filter(p => p.state !== "here"),
            wifi: (Array.isArray(words.wifi) ? words.wifi : []).map(n => ({ name: MoveIn.words(n.name, 400), open: n.open === true }))
        };
    }

    function newPins(raw: var, here: var): var {
        const fresh = MoveIn.pins(raw).filter((p, i, all) => all.indexOf(p) === i && !here.includes(p));
        const known = p => root.services.apps.entryOf(p) !== null;
        return { fresh: fresh.filter(known), missing: fresh.filter(p => !known(p)) };
    }

    function keyText(key: string): string {
        return key === "" ? Tr.tr("no key") : root.services.shortcuts.parts(key).join(" + ");
    }

    function kindsOf(offer: var): var {
        const kind = (id, title, sub, more) => Object.assign({ id, title, sub, files: 1, bytes: 0, new: 0, cloud: 0, counted: true, free: root.said.free, alone: false, full: "" }, more);
        const setups = offer.setups.list;
        const pins = offer.bar.fresh.length + offer.start.fresh.length;
        const keys = Object.keys(offer.keys.free).length;
        const commands = root.withSetups ? offer.setups.commands : [];
        return [
            ...(setups.length > 0 ? [kind("setups", Tr.tr("Setups: %1").arg(setups.length), Tr.tr("Widgets, wallpaper, colors, pointer, taskbar"), { bytes: root.said.bytes, new: root.said.bytes })] : []),
            ...commands.map(c => kind(`command:${c.setup}/${c.key}`, Tr.tr("A widget that runs a command"), Tr.tr("Mark it only if you know this command"), { alone: true, full: c.command })),
            ...(pins > 0 ? [kind("pins", Tr.tr("Pinned programs: %1").arg(pins), Tr.tr("Beside those that are pinned here"))] : []),
            ...(keys > 0 ? [kind("keys", Tr.tr("Your own shortcuts: %1").arg(keys), "")] : []),
            ...offer.keys.asked.map(k => kind(`key:${k.id}`, `${root.keyText(k.key)}: ${k.there}`, k.here ? Tr.tr("Here it is: %1").arg(k.here) : k.chosen ? Tr.tr("Here you chose %1 for it").arg(root.keyText(k.hereKey)) : Tr.tr("Here this key does something else"), { alone: true })),
            ...(offer.programs.length > 0 ? [kind("programs", Tr.tr("List of programs: %1 are not here").arg(offer.programs.length), Tr.tr("None is installed by itself, each opens in the store"))] : []),
            ...offer.wifi.map((n, i) => kind(`wifi:${i}`, Tr.tr("Wi-Fi: %1").arg(n.name), n.open ? Tr.tr("Open, without a password. This computer connects to it by itself") : "", { alone: true }))
        ];
    }

    function bring(record: var, marked: var, paths: var): void {
        const has = id => marked.includes(id);
        const offer = root.offer;
        if (has("setups"))
            root.bringSetups(record, offer, paths, marked.filter(m => m.startsWith("command:")).map(m => m.slice(8)));
        if (has("pins")) {
            const [bar, start] = [offer.bar.fresh, offer.start.fresh];
            record.before.pins = { bar, start };
            record.pins = bar.length + start.length;
            record.left.push(...offer.bar.missing, ...offer.start.missing);
            root.services.apps.setBarPins([...root.services.apps.pinnedBar, ...bar]);
            GlobalConfig.launcher.favouriteApps = [...GlobalConfig.launcher.favouriteApps, ...start];
        }
        const asked = offer.keys.asked.filter(k => has(`key:${k.id}`));
        const keys = Object.assign({}, has("keys") ? offer.keys.free : {}, ...asked.filter(k => k.loses).map(k => ({ [k.loses]: "" })), ...asked.map(k => ({ [k.id]: k.key })));
        const ids = Object.keys(keys);
        if (ids.length > 0) {
            const own = root.services.shortcuts.own;
            record.before.keys = ids.map(id => ({ id, was: own[id] ?? id, now: keys[id] }));
            record.keys = ids.length;
            record.left.push(...offer.keys.left);
            ids.forEach(id => root.services.shortcuts.set(id, keys[id]));
        }
        if (has("programs"))
            record.programs = offer.programs;
    }

    function bringSetups(record: var, offer: var, paths: var, allowed: var): void {
        const list = MoveIn.withPictures(MoveIn.withoutCommands(offer.setups.list, allowed), paths);
        const before = root.services.setups.takeIn(list, offer.worn);
        record.setupsFailed = before === null;
        if (before === null)
            return;
        record.before.setups = before;
        record.setups = list.map(s => s.name);
        record.commands = offer.setups.commands.filter(c => !allowed.includes(`${c.setup}/${c.key}`)).map(c => c.command);
        record.left.push(...offer.setups.left);
    }

    function takeBack(before: var): void {
        const s = root.services;
        if (before.setups)
            s.setups.takeOut(before.setups);
        if (before.pins) {
            s.apps.setBarPins(s.apps.pinnedBar.filter(p => !before.pins.bar.includes(p)));
            GlobalConfig.launcher.favouriteApps = [...GlobalConfig.launcher.favouriteApps].filter(p => !before.pins.start.includes(p));
        }
        (before.keys ?? []).filter(k => s.shortcuts.sort(s.shortcuts.own[k.id] ?? k.id) === s.shortcuts.sort(k.now)).forEach(k => s.shortcuts.set(k.id, k.was));
    }

    function named(names: var): string {
        const shown = names.slice(0, 10).map(n => MoveIn.words(n, 80)).join(", ");
        return names.length > 10 ? `${shown}, …` : shown;
    }

    function told(record: var): var {
        const nets = state => (record.wifi ?? []).filter(n => n.state === state).map(n => n.name);
        const row = (id, title, names) => names?.length > 0 ? [{ id, title: title.arg(names.length), sub: root.named(names), notes: [] }] : [];
        const count = (id, title, number) => number > 0 ? [{ id, title: title.arg(number), sub: "", notes: [] }] : [];
        const plain = (id, title, sub) => [{ id, title, sub, notes: [] }];
        return [
            ...row("setups", Tr.tr("Setups: %1"), record.setups),
            ...(record.setupsFailed ? plain("setups-failed", Tr.tr("The setups did not come"), Tr.tr("The style was just changing. Bring them again")) : []),
            ...row("commands", Tr.tr("Widgets with a command that was not marked: %1"), record.commands),
            ...count("pins", Tr.tr("Pinned programs: %1"), record.pins),
            ...count("keys", Tr.tr("Your own shortcuts: %1"), record.keys),
            ...row("wifi", Tr.tr("Wi-Fi: %1"), nets("came")),
            ...row("wifi-there", Tr.tr("Wi-Fi that was here already: %1"), nets("there")),
            ...row("wifi-failed", Tr.tr("Wi-Fi that could not be saved: %1"), nets("failed")),
            ...(record.wifiFailed ? plain("wifi-none", Tr.tr("The Wi-Fi did not come"), Tr.tr("The network service did not take it. Bring it again")) : []),
            ...row("left", Tr.tr("Not known here, left out: %1"), record.left),
            ...(record.programs?.length > 0 ? plain("programs", Tr.tr("List of programs: %1 are not here").arg(record.programs.length), Tr.tr("Each opens in the store from Settings, Accounts")) : [])
        ];
    }

    function programRows(record: var): var {
        return (record?.programs ?? []).map(p => ({ id: p.id, title: p.id, sub: p.state === "store" ? "" : Tr.tr("The store does not have it"), off: p.state !== "store" }));
    }

    function openProgram(id: string): void {
        Quickshell.execDetached([`${Paths.modules}/store/open`, `search:${id}`]);
    }

    function toSave(): var {
        const s = root.services;
        const { setups, pictures } = MoveIn.toSave(s.setups.list, s.setups.ownPicture, s.setups.ofThisPc);
        return { pictures, words: { name: s.near.hostName, setups, worn: s.setups.worn, pins: s.apps.pinnedBar, favourites: [...GlobalConfig.launcher.favouriteApps], keys: s.shortcuts.own } };
    }
}
