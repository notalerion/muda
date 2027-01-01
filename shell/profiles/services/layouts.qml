// SPDX-License-Identifier: GPL-3.0-or-later
// Keyboard layouts: which there are, which one is in use, switch, add and remove (layouts.py).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Caelestia.I18n
import Caelestia.Services
import qs.services
import qs.utils

Scope {
    id: root

    // In use: { layout, variant, name, mark ("ENG"), language ("English") }
    readonly property var list: root.chosen.map(c => root.describe(c.layout, c.variant))
    property int current: 0
    readonly property var active: root.list[root.current] ?? null
    // Every one there is: { layout, variant, name, lang }; after load()
    property var all: []
    // Of those the ones in use, for their names
    property var named: []
    property string namesAsked: ""
    readonly property bool full: root.chosen.length >= 4 // XKB takes four
    property string error: ""
    // Under a field for a password: what the keyboard says of itself, never what is typed. "" when there is nothing to say
    readonly property string passwordNote: [Hypr.capsLock ? Tr.tr("Caps Lock is on") : "", root.list.length > 1 && root.active ? Tr.tr("Keyboard layout: %1").arg(root.active.name) : ""].filter(Boolean).join(" · ")

    property var chosen: []
    // Keyboards with a layout of their own (deviceKeys): theirs is not the one of the system
    property var apart: []

    // Each window keeps what was switched in it: a choice of Settings, shown with two or more in the list
    readonly property bool canKeep: root.list.length > 1
    readonly property bool wantsKeep: kept.values.eachWindow
    readonly property bool keeps: root.canKeep && root.wantsKeep
    readonly property string panel: "panel"
    // The address of the window that has the keys, `panel` for Start, search and the like, "" on an empty desktop
    readonly property string place: {
        const used = Hyprland.activeToplevel;
        const ownWindow = used !== null && (used.wayland?.appId ?? "org.quickshell") === "org.quickshell";
        return Qt.application.state === Qt.ApplicationActive && !ownWindow ? root.panel : used?.address ?? "";
    }
    readonly property bool locked: SessionManager.locked
    // The key that writes accents: "" none, "ralt", "rctrl", "menu" or "caps". hypr/hyprland/compose_key.lua does it
    readonly property string compose: root.composeNames[kept.values.compose] ? kept.values.compose : ""
    readonly property var composeNames: ({ ralt: Tr.tr("Right Alt"), rctrl: Tr.tr("Right Ctrl"), menu: Tr.tr("Menu key"), caps: "Caps Lock" })
    readonly property var composeChoices: {
        const loses = ({
            ralt: Tr.tr("Right Alt, then no longer Alt"),
            rctrl: Tr.tr("Right Ctrl, then no longer Ctrl"),
            menu: Tr.tr("Menu key, then opens no menu"),
            caps: Tr.tr("Caps Lock, then no longer locks capitals")
        });
        const offered = Object.keys(loses).filter(key => key === root.compose || root.free?.includes(key));
        return [{ text: Tr.tr("Off"), value: "" }, ...offered.map(key => ({ text: loses[key], value: key }))];
    }
    readonly property string composeText: {
        if (root.composeLost !== "")
            return Tr.tr("%1 is needed for signs on one of your keyboards now, so it no longer writes accents").arg(root.composeNames[root.composeLost]);
        const pressed = Tr.tr("Press it, let go, then two other keys");
        return root.free && !root.free.includes("ralt") ? `${pressed}. ${Tr.tr("Right Alt is not offered: it writes signs on one of your keyboards")}` : pressed;
    }
    readonly property string composeExamples: {
        const key = root.composeNames[root.compose] ?? Tr.tr("The key");
        const lines = [["'", "e", "é"], ["~", "n", "ñ"], ["s", "s", "ß"]].map(([first, second, letter]) => Tr.tr("%1, then %2 and %3 give %4").arg(key).arg(first).arg(second).arg(letter));
        return [...lines, Tr.tr("On the sign-in screen the key keeps its usual job.")].join("\n");
    }
    // Of these keys the ones no layout in use needs, null until asked
    property var free: null
    property string composeLost: ""
    property bool wantsFree: false
    // Each kind of keyboard once: "us,de|,|compose:caps"
    property var boards: []

    // By place: the layout switched there, "es:nodeadkeys"
    property var held: ({})
    property int switches: 0

    onApartChanged: root.read()
    onBoardsChanged: root.askFree()
    onComposeChanged: root.askFree()
    onPlaceChanged: root.giveBack()
    onLockedChanged: root.giveBack()
    onKeepsChanged: {
        root.held = {};
        root.hold();
    }

    function keepForEach(on: bool): void {
        kept.change({ eachWindow: on });
    }

    function setCompose(key: string): void {
        root.composeLost = "";
        root.wearCompose(key);
    }

    function wearCompose(key: string): void {
        kept.change({ compose: key });
        Hypr.extras.message(`eval require("hyprland.compose_key").set(${Hypr.luaString(key)})`);
    }

    function askFree(): void {
        if (root.boards.length === 0 || !root.wantsFree && root.compose === "")
            return;
        const asked = root.boards;
        asker.call(["free", ...asked], said => {
            if (!said.ok || asked !== root.boards)
                return;
            root.free = said.free;
            if (root.compose === "" || said.free.includes(root.compose))
                return;
            root.composeLost = root.compose;
            root.wearCompose("");
        });
    }

    function idOf(entry: var): string {
        return entry ? `${entry.layout}:${entry.variant}` : "";
    }

    function hold(): void {
        if (root.keeps && !root.locked && root.place !== "")
            root.held = Object.assign({}, root.held, { [root.place]: root.idOf(root.active) });
    }

    // A window where nothing was switched has the first layout, a panel the one of the window behind it
    function giveBack(): void {
        if (!root.keeps || root.locked || root.place === "")
            return;
        const own = root.list.findIndex(entry => root.idOf(entry) === root.held[root.place]);
        const next = own >= 0 ? own : root.place === root.panel ? root.current : 0;
        if (next !== root.current)
            root.turn(next);
    }

    function forget(address: string): void {
        if (address in root.held)
            root.held = Object.keys(root.held).filter(place => place !== address).reduce((out, place) => Object.assign(out, { [place]: root.held[place] }), {});
    }

    function step(by: int): void {
        if (root.list.length > 1)
            root.use((root.current + by + root.list.length) % root.list.length);
    }

    function use(index: int): void {
        if (index < 0 || index >= root.list.length)
            return;
        root.turn(index);
        root.hold();
    }

    function turn(index: int): void {
        root.current = index;
        root.switches += 1;
        Hypr.extras.message(`switchxkblayout all ${index}`);
    }

    function load(): void {
        root.wantsFree = true;
        root.askFree();
        if (root.all.length === 0)
            lister.call(["list"], said => {
                root.error = said.ok ? root.error : said.error;
                root.all = said.all ?? [];
            });
    }

    function askNames(): void {
        const ids = root.chosen.map(root.idOf);
        if (ids.length === 0 || ids.join() === root.namesAsked)
            return;
        root.namesAsked = ids.join();
        lister.call(["list", ...ids], said => root.named = said.all ?? []);
    }

    function has(layout: string, variant: string): bool {
        return root.list.some(c => c.layout === layout && c.variant === variant);
    }

    function add(layout: string, variant: string): void {
        if (!root.full && !root.has(layout, variant))
            root.save([...root.chosen, { layout: layout, variant: variant }]);
    }

    function canRemove(index: int): bool {
        return index < root.list.length && root.list.length > 1;
    }

    function canLead(index: int): bool {
        return index > 0 && index < root.list.length;
    }

    function remove(index: int): void {
        if (root.canRemove(index))
            root.save(root.chosen.filter((c, i) => i !== index));
    }

    // Up in the list: the first one is the layout after login
    function first(index: int): void {
        if (!root.canLead(index))
            return;
        root.save([root.chosen[index], ...root.chosen.filter((c, i) => i !== index)]);
    }

    function save(next: var): void {
        if (saver.busy)
            return;
        saver.call(["set", ...next.map(c => `${c.layout}:${c.variant}`)], said => {
            root.error = said.error ?? "";
            root.read();
        });
    }

    // Three letters of the language's own name, as Windows writes them: ENG, ESP, POR
    function describe(layout: string, variant: string): var {
        const known = [...root.named, ...root.all].find(e => e.layout === layout && e.variant === variant);
        const lang = known?.lang || ({ us: "en", gb: "en", latam: "es", br: "pt" })[layout] || layout;
        const locale = Qt.locale(lang);
        const own = locale.name === "C" ? "" : locale.nativeLanguageName.replace(/ de España$/, "").replace(/^(American|British) /, "");
        return {
            layout: layout,
            variant: variant,
            name: known?.name ?? layout.toUpperCase(),
            language: own ? own[0].toUpperCase() + own.slice(1) : (known?.name ?? layout.toUpperCase()),
            mark: (own || lang).slice(0, 3).toUpperCase()
        };
    }

    function read(): void {
        const asked = root.switches;
        Hypr.extras.batchRequest(["j/devices"], said => {
            if (asked !== root.switches) {
                Qt.callLater(root.read);
                return;
            }
            const every = said.keyboards ?? [];
            const usual = every.filter(k => !root.apart.includes(k.name) && !k.name.startsWith("hl-virtual-keyboard"));
            const boards = usual.length > 0 ? usual : every;
            const kinds = [...new Set(every.filter(k => k.layout && !k.name.startsWith("hl-virtual-keyboard")).map(k => [k.layout, k.variant ?? "", k.options ?? ""].join("|")))].sort();
            if (kinds.join("\n") !== root.boards.join("\n"))
                root.boards = kinds;
            const board = boards.find(k => k.main) ?? boards[0];
            if (!board)
                return;
            const variants = String(board.variant ?? "").split(",");
            const next = String(board.layout ?? "").split(",").filter(Boolean).map((l, i) => ({ layout: l.trim(), variant: (variants[i] ?? "").trim() }));
            root.current = Math.max(0, Number(board.active_layout_index ?? 0));
            if (JSON.stringify(next) !== JSON.stringify(root.chosen)) {
                root.chosen = next;
                root.giveBack();
            }
            if (next.length > 1)
                root.askNames();
        });
    }

    Component.onCompleted: root.read()

    Kept {
        id: kept

        name: "layouts"
        standards: ({ eachWindow: false, compose: "" })
    }

    HelperProcess {
        id: lister

        script: "layouts.py"
    }

    HelperProcess {
        id: asker

        script: "layouts.py"
        latest: true
    }

    HelperProcess {
        id: saver

        script: "layouts.py"
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "activelayout" || event.name === "configreloaded")
                Qt.callLater(root.read);
            else if (event.name === "closewindow")
                root.forget(event.data);
        }
    }
}
