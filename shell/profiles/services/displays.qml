// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Caelestia.I18n
import Caelestia.Services
import qs.services
import qs.utils
import "displays.js" as Screens

// Resolution, rate, scale, orientation and place of the screens. A change is tried at once and goes
// back by itself after 15 seconds, unless keep() is called, or by the compositor after 18 if the shell ends; kept ones are in STATE/displays.json,
// per monitor description. hypr/hyprland.lua reads that file at login. No file of the user is written.
// Also the main screen, that everything else asks for here; hypr/hyprland/displays.lua has the same rule.
Scope {
    id: root

    // Projecting: "extend", "duplicate", "first" (this screen only) or "second" (the others only).
    // While screens are duplicated or off, nothing else here can be changed
    property string mode: "extend"
    readonly property bool free: root.mode === "extend"
    readonly property var modes: ["first", "duplicate", "extend", "second"]
    // The screens as they were before the first change
    property var arrangement: []
    property string mainBefore: ""
    property string setBefore: ""
    readonly property var monitors: [...Hypr.monitors.values].filter(m => m.name !== "FALLBACK").sort((a, b) => a.id - b.id)
    readonly property var outputs: root.arrangement.length > 0 ? root.arrangement.map(m => m.output) : root.monitors.map(m => m.name)
    readonly property string first: root.outputs.find(n => Screens.isPanel(n)) ?? root.outputs.find(n => n === (root.arrangement.length > 0 ? root.mainBefore : root.main)) ?? root.outputs[0] ?? ""
    // The panel of Win + P: the place in `modes` that is lit, and in its question whether "Keep" is
    property int choice: 2
    property var elsewhere: null
    // Below the modes: the windows of the other screens
    readonly property bool fetchLit: root.choice === root.modes.length
    property bool keepLit: false
    // Seconds left to say "Keep"; then modeBefore comes back
    property alias modeLeft: modeTime.left
    property string modeBefore: "extend"
    readonly property bool trying: root.modeLeft > 0
    readonly property string session: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ?? ""
    property bool taken: false

    signal modeKept(screens: string, mode: string)
    signal panelDone
    signal turnedByHand(name: string)
    // { name, size, was, set }: the energy saver, or the battery, holds this screen at `set` for a while; kept is what it was
    readonly property var slowed: Saver.slowed

    // [{ name, key, model, width, height, rate, x, y, scale, transform, mm, can, modes }], width and height as the panel has them,
    // mm: { w, h } as it stands on the desk, null when the screen does not tell
    readonly property var list: Screens.listOf(JSON.parse(root.told), root.sums)
    readonly property string told: Screens.told(root.monitors.map(m => m.lastIpcObject).filter(o => o?.width > 0))

    // Connector -> checksum of the EDID, only for screens without a serial of their own (ticket 34 fills it)
    property var sums: ({})
    onSumsChanged: Qt.callLater(root.restore)

    function has(key: string): bool {
        return Boolean(Screens.keptFor(root.stored.screens, key));
    }

    // Seconds left to answer; 0: nothing to answer
    property alias left: answerTime.left
    readonly property bool busy: root.left > 0
    readonly property bool asking: root.busy && root.tried === null
    // { name, back, rate }: a new screen at its highest rate, or { name, back, colour }: HDR or a colour profile;
    // asked about on that screen itself (ScreenCheck.qml)
    property var tried: null
    // Connector -> the higher rate the compositor offers for a screen nobody was asked about
    property var offers: ({})
    // Connectors whose rate the user chose in the change that is asked about
    property var chosen: []
    property var handTurned: []
    property bool waiting: false
    readonly property bool mayTry: !root.waiting && root.free && !root.trying && !SessionManager.locked && !Saver.on && !ChargerSide.slow
    onMayTryChanged: {
        if (root.mayTry && store.settled)
            Qt.callLater(root.tryFaster);
    }
    // { screens: { key: {..., open: true while its higher rate was not asked about} }, main: key, sets: { keys of the screens together: { main, screens } },
    //   options: {...}, panelOff: name while the lid is closed, before: [...] while asking,
    //   colour: { key: { vrr: "off", "games" or "always", hdr: "off", "auto" or "always", sdr: brightness of what is not HDR, icc: path } },
    //   turned: { name, set, was } while rotation.qml has the screen at `set`; `was` is what the user chose }
    readonly property alias stored: store.stored

    // The screens that are here now, as one name: what was kept for these goes first
    readonly property string setKey: root.list.map(s => s.key).sort().join(" + ")

    readonly property string main: Screens.mainOf(root.list, [root.stored.sets?.[root.setKey]?.main, root.stored.main], root.lidClosed) || (Quickshell.screens[0]?.name ?? "")
    // What the taskbar kept before there was one main screen for everything; taken over once
    property string formerMain: ""
    readonly property bool lidClosed: PowerManager.lidClosed

    // tokens.holdWindows of the style; hypr/profiles says the same to the compositor
    property bool styleHolds: true
    readonly property var defaults: ({
            popups: "main", // notifications and volume: "main", "focus" (where I am working) or "all"
            hold: root.styleHolds, // a dragged window sticks at the edge between two screens
            remember: true, // programs open on the screen where they were closed
            crossEdges: true,
            sharpX11: true
        })

    readonly property bool scaledX11: (root.list.find(s => s.name === root.main)?.scale ?? 1) > 1
    readonly property var x11Ways: [
        { text: Tr.tr("Sharp"), value: true },
        { text: Tr.tr("Enlarged"), value: false }
    ]

    // Big numbers on the screens for a moment
    property bool identifying: false

    function setMain(name: string): void {
        const s = root.list.find(s => s.name === name);
        if (!s || name === root.main)
            return;
        root.write({ main: s.key, sets: root.setsWith({ main: s.key }) });
    }

    function setsWith(part: var): var {
        return Object.assign({}, root.stored.sets, { [root.setKey]: Object.assign({}, root.stored.sets?.[root.setKey], part) });
    }

    function get(key: string): var {
        const value = root.stored.options?.[key];
        return typeof value === typeof root.defaults[key] ? value : root.defaults[key];
    }

    function set(key: string, value: var): void {
        if (key in root.defaults && typeof value === typeof root.defaults[key])
            root.write({ options: Object.assign({}, root.stored.options, { [key]: value }) });
    }

    // Notifications, volume and brightness on this screen?
    function shows(name: string): bool {
        const where = root.get("popups");
        if (where === "all")
            return true;
        const focused = where === "focus" ? Hypr.focusedMonitor?.name ?? "" : "";
        return name === (focused || root.main);
    }

    function identify(): void {
        root.identifying = true;
        numbers.restart();
    }

    // Lid closed next to another screen: the panel goes dark and its windows go there
    function followLid(): void {
        const panel = root.list.find(s => Screens.isPanel(s.name));
        if (root.lidClosed && root.free && !root.busy && panel && root.list.length > 1) {
            root.write({ panelOff: panel.name });
            root.send(`require("hyprland.displays").set({ { output = ${Hypr.luaString(panel.name)}, disabled = true } })`);
        } else if (root.stored.panelOff && (!root.lidClosed || root.list.length === 0)) {
            const name = root.stored.panelOff;
            root.write({ panelOff: undefined });
            root.send(`require("hyprland.displays").set({ { output = ${Hypr.luaString(name)}, disabled = false, mode = "preferred", position = "auto", scale = "auto" } })`);
        }
    }

    onLidClosedChanged: atRest.restart()

    // What a page offers for a screen: [{ text, value }], and pick() to try one

    function resolutions(s: var): var {
        const seen = [];
        for (const m of [...(s?.modes ?? [])].sort((a, b) => b.width * b.height - a.width * a.height || b.width - a.width)) {
            const text = `${m.width} × ${m.height}`;
            if (!seen.some(o => o.text === text))
                seen.push({ text, value: `${m.width}x${m.height}` });
        }
        return seen;
    }

    function rates(s: var): var {
        const all = (s?.modes ?? []).filter(m => m.width === s.width && m.height === s.height).sort((a, b) => b.rate - a.rate);
        return all.map(m => ({
                    text: Tr.tr("%1 Hz").arg(Math.round(m.rate * 100) / 100),
                    value: m.rate
                }));
    }

    function scales(s: var): var {
        if (!s)
            return [];
        const list = Screens.scalesFor(s);
        if (!list.some(v => Math.abs(v - s.scale) < 0.005))
            list.push(s.scale);
        return list.sort((a, b) => a - b).map(v => ({
                    text: `${Math.round(v * 100)}%`,
                    value: v
                }));
    }

    readonly property var turns: [
        { text: Tr.tr("Landscape"), value: 0 },
        { text: Tr.tr("Portrait"), value: 1 },
        { text: Tr.tr("Landscape (flipped)"), value: 2 },
        { text: Tr.tr("Portrait (flipped)"), value: 3 }
    ]

    // The offered value that is in use now
    function current(s: var, what: string): var {
        if (what === "resolution")
            return s ? `${s.width}x${s.height}` : "";
        if (what === "rate")
            return s?.rate ?? 0;
        if (what === "scale")
            return root.scales(s).find(o => Math.abs(o.value - s.scale) < 0.005)?.value ?? 1;
        return s?.transform ?? 0;
    }

    function pick(s: var, what: string, value: var, first: string): void {
        const part = {};
        if (what === "resolution") {
            const [width, height] = value.split("x").map(Number);
            const fit = s.modes.filter(m => m.width === width && m.height === height);
            // The rate in use if this resolution has it, else its fastest
            const mode = fit.find(m => Math.abs(m.rate - s.rate) < 0.5) ?? fit.sort((a, b) => b.rate - a.rate)[0];
            Object.assign(part, mode);
        } else {
            part[what === "orientation" ? "transform" : what] = value;
        }
        root.change({ [s.name]: part }, first);
    }

    // Screens as they are drawn on a page: moved() gives them with one put elsewhere, place() tries them
    readonly property var sized: root.list.map(s => Object.assign({}, s, Screens.size(s)))

    function moved(screens: var, name: string, x: real, y: real): var {
        const stays = name === root.main ? root.list.find(s => s.name !== name)?.name ?? name : root.main;
        return Screens.settle(screens.map(s => s.name === name ? Object.assign({}, s, { x, y }) : s), stays);
    }

    function place(screens: var): void {
        const parts = {};
        for (const s of screens)
            parts[s.name] = { x: s.x, y: s.y };
        root.change(parts, root.main);
    }

    property bool sent: false

    function send(lua: string): void {
        root.sent = true;
        Hypr.extras.message(`eval ${lua}`);
    }

    function ruleList(screens: var): string {
        const rules = screens.map(s => `{ output = ${Hypr.luaString(s.name)}, screen = ${Hypr.luaString(s.key)}, mode = ${Hypr.luaString(`${s.width}x${s.height}@${Number(s.rate).toFixed(3)}`)}, position = ${Hypr.luaString(`${s.x}x${s.y}`)}, scale = ${s.scale}, transform = ${s.transform}, colour = ${root.colourTable(s.colour ?? root.colourOf(s))} }`);
        return `{ ${rules.join(", ")} }`;
    }

    function setLine(screens: var): string {
        return `require("hyprland.displays").set(${root.ruleList(screens)})`;
    }

    // Also for a screen that is not here: it gets its rule when it comes again
    function backLine(screens: var): string {
        return `require("hyprland.displays").give_back(${root.ruleList(screens)})`;
    }

    function apply(screens: var): void {
        if (screens.length > 0)
            root.send(root.setLine(screens));
    }

    // Try a change. parts: { name: { width, height, rate, scale, transform, x, y } }, any of them
    function change(parts: var, first: string): void {
        if (!root.free || root.busy || root.list.length === 0)
            return;
        root.write({ before: root.list });
        root.chosen = Object.keys(parts).filter(name => "rate" in parts[name] || "width" in parts[name]);
        root.handTurned = root.list.filter(s => (parts[s.name]?.transform ?? s.transform) !== s.transform).map(s => s.name);
        root.left = 15;
        root.send(`${root.guard(root.backLine(root.list))} ${root.setLine(Screens.settle(root.list.map(s => Screens.changed(s, parts[s.name])), first))}`);
    }

    // A change that nobody is asked about
    function adopt(parts: var, first: string): void {
        if (!root.free || root.busy || root.list.length === 0)
            return;
        const next = Screens.settle(root.list.map(s => Screens.changed(root.meant(s), parts[s.name])), first);
        root.apply(next);
        root.remember(next);
    }

    function ownRate(s: var): real {
        const held = root.slowed;
        return held && held.name === s.name && held.size === `${s.width}x${s.height}` && Math.abs(s.rate - held.set) < 0.5 ? held.was : s.rate;
    }

    function ownTurn(s: var): int {
        const turned = root.stored.turned;
        return turned?.name === s.name && s.transform === turned.set ? turned.was : s.transform;
    }

    // As it should stand now: what was kept, and turned as the sensor says
    function meant(s: var): var {
        const turned = root.stored.turned;
        return Object.assign({}, s, root.keptHere(s), turned?.name === s.name ? { transform: turned.set } : {});
    }

    function turn(name: string, transform: int): void {
        const s = root.list.find(s => s.name === name);
        if (!s || !root.free || root.busy)
            return;
        const before = root.stored.turned?.name === name ? root.stored.turned : null;
        const was = before?.was ?? s.transform;
        root.noteTurn(transform === was ? undefined : { name, set: transform, was });
        if (s.transform !== transform || (before?.set ?? transform) !== transform)
            root.apply(Screens.settle(root.list.map(each => {
                const { x, y } = root.meant(each);
                return Object.assign({}, each, { x, y }, each === s ? { transform } : {});
            }), root.main));
    }

    function turnBack(name: string): void {
        const turned = root.stored.turned;
        if (turned?.name === name)
            root.turn(name, turned.was);
    }

    function noteTurn(turned: var): void {
        if (turned || root.stored.turned)
            root.write({ turned });
    }

    function keep(): void {
        if (!root.asking)
            return;
        const gone = (root.stored.before ?? []).filter(b => !root.list.some(s => s.key === b.key));
        root.left = 0;
        Hypr.extras.message(`eval ${root.guard("")} ${root.backLine(gone)}`);
        root.chosen.forEach(root.dropOffer);
        if (root.handTurned.includes(root.stored.turned?.name))
            root.noteTurn(undefined);
        root.remember(root.list);
        root.handTurned.forEach(name => root.turnedByHand(name));
        atRest.restart();
    }

    function dropOffer(name: string): void {
        root.offers = Object.assign({}, root.offers, { [name]: 0 });
    }

    function canGoFaster(s: var): bool {
        return root.offers[s.name] > s.rate + 1;
    }

    function askForOffers(): void {
        root.offers = {};
        Hypr.extras.message('eval require("hyprland.displays").offer_all()');
    }

    // What is kept before the try is what stays without an answer, also after a cut of power
    function tryFaster(): void {
        if (root.busy || !root.mayTry || atRest.running || answer.running)
            return;
        const s = root.list.find(root.canGoFaster);
        if (!s)
            return;
        const rate = root.offers[s.name];
        root.dropOffer(s.name);
        root.remember([s]);
        root.tryOn(s, { rate });
    }

    function tryOn(s: var, part: var): void {
        const back = root.backLine([s]);
        root.tried = Object.assign({ name: s.name, back }, part);
        root.left = 15;
        Hypr.extras.message(`eval ${root.guard(back)} ${root.setLine([Object.assign({}, s, part)])}`);
    }

    function endFaster(): void {
        root.left = 0;
        root.tried = null;
        atRest.restart();
    }

    function keepFaster(): void {
        const tried = root.tried;
        const s = root.list.find(s => s.name === tried?.name);
        if (!s)
            return;
        Hypr.extras.message(`eval ${root.guard("")}`);
        if (tried.colour)
            root.keepColour(s, tried.colour);
        else
            root.remember([Object.assign({}, s, { rate: tried.rate })]);
        root.endFaster();
    }

    function dropFaster(): void {
        if (root.tried)
            Hypr.extras.message(`eval ${root.guard("")} ${root.tried.back}`);
        root.endFaster();
    }

    // Connector -> { vrr, colour, any }: what somebody wrote in the files of Hyprland, that wins
    property var byHand: ({})
    property int usualVrr: 0
    readonly property string byHandText: Tr.tr("Set by hand in the files of Hyprland")

    readonly property var smoothWays: [
        { text: Tr.tr("Off"), value: "off" },
        { text: Tr.tr("Only in full screen"), value: "games" },
        { text: Tr.tr("Always"), value: "always" }
    ]
    readonly property var hdrWays: [
        { text: Tr.tr("Off"), value: "off" },
        { text: Tr.tr("For films and games in full screen"), value: "auto" },
        { text: Tr.tr("Always"), value: "always" }
    ]

    readonly property real sdrLeast: 0.5
    readonly property real sdrMost: 2
    // { name, sdr } while the slider moves
    property var sdrWanted: null
    property string profileError: ""

    function colourOf(s: var): var {
        return Screens.keptFor(root.stored.colour, s?.key ?? "") ?? {};
    }

    function smooth(s: var): string {
        return root.colourOf(s).vrr ?? ["off", "always", "games", "games"][root.usualVrr] ?? "off";
    }

    function hdr(s: var): string {
        return root.colourOf(s).hdr ?? "auto";
    }

    // 0 to 1
    function sdrLevel(s: var): real {
        const sdr = root.sdrWanted && root.sdrWanted.name === s?.name ? root.sdrWanted.sdr : root.colourOf(s).sdr ?? 1;
        return (sdr - root.sdrLeast) / (root.sdrMost - root.sdrLeast);
    }

    // As the file was called, without the sum in front that keeps two of one name apart
    function profileName(s: var): string {
        return String(root.colourOf(s).icc ?? "").replace(/^.*\//, "").replace(/^\d+-/, "");
    }

    function maySmooth(s: var): bool {
        return root.mayColour && !root.byHand[s?.name]?.vrr;
    }

    function mayHdr(s: var): bool {
        return root.mayColour && !root.byHand[s?.name]?.colour && root.profileName(s) === "";
    }

    function mayProfile(s: var): bool {
        return root.mayColour && !root.byHand[s?.name]?.colour && root.hdr(s) !== "always";
    }

    readonly property bool mayColour: root.free && !root.busy

    function smoothText(s: var): string {
        return root.byHand[s?.name]?.vrr ? root.byHandText : Tr.tr("The display waits for each picture of a game. If it flickers, turn this off");
    }

    function hdrText(s: var): string {
        return root.byHand[s?.name]?.colour ? root.byHandText : root.profileName(s) !== "" ? Tr.tr("Not together with a color profile: remove the profile first") : Tr.tr("Brighter lights and more colors where the picture has them");
    }

    function profileText(s: var): string {
        if (root.byHand[s?.name]?.colour)
            return root.byHandText;
        if (root.hdr(s) === "always")
            return Tr.tr("Not together with HDR that is always on");
        return root.profileError || root.profileName(s) || Tr.tr("A file (.icc) that corrects the colors of this display");
    }

    function colourTable(colour: var): string {
        const plain = v => typeof v === "string" ? Hypr.luaString(v) : String(v);
        return `{ ${["vrr", "hdr", "sdr", "icc"].filter(k => colour[k] !== undefined).map(k => `${k} = ${plain(colour[k])}`).join(", ")} }`;
    }

    function keepColour(s: var, colour: var): void {
        root.write({ colour: Object.assign({}, root.stored.colour, { [s.key]: colour }) });
    }

    function setColour(s: var, part: var): void {
        if (!s || !root.mayColour)
            return;
        const colour = Object.assign({}, root.colourOf(s), part);
        root.keepColour(s, colour);
        root.apply([Object.assign({}, s, { colour })]);
    }

    function tryColour(s: var, part: var): void {
        if (s && root.mayColour)
            root.tryOn(s, { colour: Object.assign({}, root.colourOf(s), part) });
    }

    function setSmooth(s: var, way: string): void {
        if (root.maySmooth(s) && way !== root.smooth(s))
            root.setColour(s, { vrr: way });
    }

    function setHdr(s: var, way: string): void {
        if (!root.mayHdr(s) || way === root.hdr(s))
            return;
        if (way === "always")
            root.tryColour(s, { hdr: way });
        else
            root.setColour(s, { hdr: way });
    }

    function setSdrLevel(s: var, level: real): void {
        if (!s || !root.mayHdr(s))
            return;
        root.sdrWanted = { name: s.name, sdr: Math.round((root.sdrLeast + level * (root.sdrMost - root.sdrLeast)) * 100) / 100 };
        if (!sdrSoon.running)
            sdrSoon.start();
    }

    function pickProfile(s: var): void {
        root.profileError = "";
        const name = s.name;
        FilePick.ask(Tr.tr("Select a color profile"), ["*.icc", "*.icm"], path => {
            if (!path || profileCopy.running)
                return;
            profileCopy.screen = name;
            profileCopy.exec(["sh", "-c", profileCopy.steps, "sh", path, `${Paths.state}/color-profiles`]);
        });
    }

    function dropProfile(s: var): void {
        root.setColour(s, { icc: undefined });
    }

    Timer {
        id: sdrSoon

        interval: 150
        onTriggered: {
            const { name, sdr } = root.sdrWanted;
            root.setColour(root.list.find(s => s.name === name), { sdr });
            root.sdrWanted = null;
        }
    }

    // Class and colours of a profile stand at 12 and 16, https://www.color.org/specification/ICC.1-2022-05.pdf
    Process {
        id: profileCopy

        readonly property string steps: `[ -r "$1" ] || exit
[ "$(head -c 20 -- "$1" | tail -c 8 | tr -d '\\0')" = "mntrRGB " ] || { printf other; exit; }
sum=$(cksum < "$1") && to="$2/\${sum%% *}-\${1##*/}" && mkdir -p -- "$2" && cp -- "$1" "$to" && printf %s "$to"`
        property string screen: ""

        stdout: StdioCollector {
            onStreamFinished: {
                const s = root.list.find(s => s.name === profileCopy.screen);
                root.profileError = text === "" ? Tr.tr("The file cannot be read") : text === "other" ? Tr.tr("This file is not a color profile of a display") : "";
                if (root.profileError === "" && root.mayProfile(s))
                    root.tryColour(s, { icc: text });
            }
        }
    }

    function remember(list: var): void {
        const here = {};
        for (const s of list)
            here[s.key] = Object.assign({ width: s.width, height: s.height, rate: root.ownRate(s), x: s.x, y: s.y, scale: s.scale, transform: root.ownTurn(s) }, root.canGoFaster(s) ? { open: true } : {});
        const sets = root.setsWith({ screens: Object.assign({}, root.stored.sets?.[root.setKey]?.screens, here) });
        root.write({ screens: Object.assign({}, root.stored.screens, here), sets, before: undefined });
    }

    function revert(): void {
        const before = root.stored.before ?? [];
        root.left = 0;
        root.write({ before: undefined });
        root.send(`${root.guard("")} ${root.backLine(before)}`);
        atRest.restart();
    }

    function keptHere(s: var): var {
        return Screens.keptFor(root.stored.sets?.[root.setKey]?.screens, s.key) ?? Screens.keptFor(root.stored.screens, s.key);
    }

    // What was kept, for the screens that are here now
    function restore(): void {
        if (root.busy || !root.free)
            return;
        const coloured = Object.keys(root.stored.colour ?? {}).length > 0 || root.list.some(s => root.byHand[s.name]?.any);
        if (!root.stored.turned && !coloured && !root.list.some(s => root.keptHere(s)))
            return;
        const next = Screens.settle(root.list.map(root.meant), root.main);
        if (coloured || next.some(s => !Screens.same(s, root.list.find(n => n.name === s.name))))
            root.apply(next);
    }

    function modeLines(mode: string): string {
        const lines = root.arrangement.map(m => {
            const isFirst = m.output === root.first;
            const off = (mode === "first" && !isFirst) || (mode === "second" && isFirst);
            const mirror = mode === "duplicate" && !isFirst ? root.first : "";
            return { off, line: `{ output = ${Hypr.luaString(m.output)}, disabled = ${off}, mode = ${Hypr.luaString(m.mode)}, position = ${Hypr.luaString(m.position)}, scale = ${m.scale}, transform = ${m.transform}, mirror = ${Hypr.luaString(mirror)} }` };
        });
        // First on, then off: there is always one screen
        return `require("hyprland.displays").set({ ${lines.sort((a, b) => Number(a.off) - Number(b.off)).map(l => l.line).join(", ")} })`;
    }

    function guard(back: string): string {
        return `local ok, d = pcall(require, "hyprland.displays") if ok then d.trial(${back === "" ? "" : `18, function() ${back} end`}) end`;
    }

    function project(mode: string): bool {
        if (root.busy || mode === root.mode || !root.modes.includes(mode) || root.outputs.length < 2)
            return false;
        if (root.arrangement.length === 0) {
            root.mainBefore = root.main;
            root.setBefore = root.setKey;
            root.arrangement = root.monitors.map(m => {
                const o = m.lastIpcObject;
                return { output: m.name, mode: `${o.width}x${o.height}@${Number(o.refreshRate).toFixed(3)}`, position: `${o.x}x${o.y}`, scale: o.scale, transform: o.transform };
            });
        }
        Hypr.extras.message(`eval ${root.guard(root.trying ? root.modeLines(root.modeBefore) : "")} ${root.modeLines(mode)}`);
        root.mode = mode;
        if (mode === "extend")
            root.arrangement = [];
        root.noteMode();
        return true;
    }

    function noteMode(): void {
        const project = root.mode === "extend" ? undefined : { session: root.session, mode: root.mode, main: root.mainBefore, set: root.setBefore, arrangement: root.arrangement, back: root.trying ? root.modeBefore : "" };
        if (project || root.stored.project)
            root.write({ project });
    }

    function takeMode(): void {
        if (root.taken)
            return;
        root.taken = true;
        const kept = root.stored.project;
        if (!kept)
            return;
        if (kept.session !== root.session || !root.modes.includes(kept.mode) || !Array.isArray(kept.arrangement)) {
            root.noteMode();
            return;
        }
        root.mainBefore = String(kept.main ?? "");
        root.setBefore = String(kept.set ?? "");
        root.arrangement = kept.arrangement;
        root.mode = kept.mode;
        if (kept.back)
            root.project(kept.back);
        else
            root.lookPulled();
    }

    function tryMode(mode: string): void {
        if (root.trying || root.busy)
            return;
        root.panelDone();
        if (mode === root.mode || root.outputs.length < 2)
            return;
        root.modeBefore = root.mode;
        root.keepLit = false;
        root.modeLeft = mode === "extend" ? 0 : 15;
        if (!root.project(mode))
            root.modeLeft = 0;
        else if (!root.trying)
            root.modeKept(root.setBefore, mode);
    }

    function keepMode(): void {
        if (!root.trying)
            return;
        root.endTrial();
        root.modeKept(root.setBefore, root.mode);
    }

    function dropMode(): void {
        if (!root.trying)
            return;
        root.project(root.modeBefore);
        root.endTrial();
    }

    function endTrial(): void {
        root.modeLeft = 0;
        Hypr.extras.message(`eval ${root.guard("")}`);
        root.noteMode();
        root.panelDone();
    }

    function allOn(): void {
        root.project("extend");
        if (root.trying)
            root.endTrial();
    }

    function beginChoice(): void {
        root.choice = root.modes.indexOf(root.mode);
    }

    function step(by: int): void {
        if (root.trying)
            root.keepLit = !root.keepLit;
        else if (root.outputs.length > 1)
            root.choice = root.fetchLit ? 0 : (root.choice + by + root.modes.length) % root.modes.length;
    }

    function stepAll(by: int, screenName: string): void {
        const places = root.modes.length + (root.elsewhere.offers(screenName) ? 1 : 0);
        if (root.trying || root.outputs.length < 2)
            root.step(by);
        else
            root.choice = (root.choice + by + places) % places;
    }

    function fetch(screenName: string): void {
        root.elsewhere.press(screenName);
        root.panelDone();
    }

    function pressed(event: var, screenName: string): bool {
        if (event.key === Qt.Key_P && !root.trying)
            root.step(1);
        else if ([Qt.Key_Right, Qt.Key_Down, Qt.Key_Tab].includes(event.key))
            root.stepAll(1, screenName);
        else if ([Qt.Key_Left, Qt.Key_Up, Qt.Key_Backtab].includes(event.key))
            root.stepAll(-1, screenName);
        else if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
            if (event.isAutoRepeat)
                return true;
            if (!root.trying && root.fetchLit)
                root.fetch(screenName);
            else if (!root.trying)
                root.tryMode(root.modes[root.choice]);
            else if (root.keepLit)
                root.keepMode();
            else
                root.dropMode();
        } else if (event.key === Qt.Key_Escape) {
            if (root.trying)
                root.dropMode();
            else
                root.panelDone();
        } else
            return false;
        return true;
    }

    ScreenCheck {
        id: answerTime

        where: root.tried?.name ?? ""
        question: Tr.tr("Can you read this?")
        words: `${root.tried?.rate ? Tr.tr("%1 Hz").arg(Math.round(root.tried.rate)) : Tr.tr("New colors")}. ${Tr.trN("Back to before in %n second", "Back to before in %n seconds", root.left)}`
        onKept: root.keepFaster()
        onDropped: root.tried ? root.dropFaster() : root.revert()
    }

    Countdown {
        id: modeTime

        onOver: root.dropMode()
    }

    // Switched off by us or pulled out? The compositor still lists the first kind
    function lookPulled(): void {
        Hypr.extras.batchRequest(["j/monitors all"], all => {
            const here = [...(all ?? [])].map(o => o.name);
            if (!root.free && here.length > 0 && root.arrangement.some(m => !here.includes(m.output)))
                root.allOn();
        });
    }

    function write(part: var): void {
        store.change(part);
    }

    // The screens of a dock come one after the other, and nobody says which is the last
    Timer {
        id: atRest

        interval: 800
        onTriggered: {
            root.sent = false;
            // The shell ended before the answer: that is a no
            if (root.stored.before && !root.busy)
                root.revert();
            else
                root.restore();
            if (root.formerMain !== "" && !root.stored.main)
                root.setMain(root.formerMain);
            root.followLid();
            if (root.sent)
                answer.restart();
            else
                root.placed();
        }
    }

    function placed(): void {
        Hypr.screensPlaced();
        root.tryFaster();
    }

    // Hyprland is silent when it takes a wanted mode as the one it has: Hyprland, MonitorRuleManager.cpp, COMPARISON_FULL_MATCH
    Timer {
        id: answer

        interval: 1000
        onTriggered: root.placed()
    }

    Timer {
        id: numbers

        interval: 3000
        onTriggered: root.identifying = false
    }

    Variants {
        model: root.identifying ? Quickshell.screens : []

        DisplayNumber {
            number: root.list.findIndex(s => s.name === screen.name) + 1
        }
    }

    Connections {
        target: Hypr

        function onScreensChanged(): void {
            if (answer.running) {
                answer.stop();
                root.placed();
            }
        }

        function onConfigReloaded(): void {
            root.left = 0;
            root.tried = null;
            root.askForOffers();
            root.modeLeft = 0;
            root.mode = "extend";
            root.arrangement = [];
            root.noteMode();
            root.panelDone();
            Hyprland.refreshMonitors();
            atRest.restart();
        }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "custom" && event.data.startsWith("muda-rate>>")) {
                const [, name, rate] = event.data.split(">>");
                root.offers = Object.assign({}, root.offers, { [name]: Number(rate) });
                atRest.restart();
                return;
            }
            if (event.name === "custom" && event.data.startsWith("muda-by-hand>>")) {
                const [, name, vrr, colour, usual] = event.data.split(">>");
                const own = { vrr: vrr === "true", colour: colour === "true" };
                root.byHand = Object.assign({}, root.byHand, { [name]: Object.assign(own, { any: own.vrr || own.colour }) });
                root.usualVrr = Number(usual);
                return;
            }
            if (event.name === "monitorremoved") {
                const gone = event.data.trim();
                root.dropOffer(gone);
                if (root.tried?.name === gone)
                    root.dropFaster();
            }
            if (event.name === "monitorremoved" && !root.free) {
                const name = event.data.trim();
                if (root.mode === "second" ? name === root.first : name !== root.first)
                    root.lookPulled();
                else
                    root.allOn();
            }
            if (event.name === "monitoradded" || event.name === "monitorremoved")
                atRest.restart();
        }
    }

    Kept {
        id: store

        name: "displays"
        folder: Paths.state
        onSaved: Hypr.extras.message('eval local ok, d = pcall(require, "hyprland.displays"); if ok then d.read() end')
        onRead: {
            if (root.busy)
                return;
            root.askForOffers();
            root.takeMode();
            atRest.restart();
        }
    }
}
