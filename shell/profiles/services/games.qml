// SPDX-License-Identifier: GPL-3.0-or-later
// All games in one place (modules/games finds them), and quiet and speed while one runs.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.State
import qs.services
import qs.utils

Scope {
    id: root

    property bool open: false
    property bool loading: false
    // Without rgd only games with an entry in the menu are found
    property bool detector: true
    property var found: []
    readonly property alias stored: kept.stored
    readonly property alias numbers: numbers
    // Own additions: [{ id, title, cover, command, source: "own" }]
    readonly property var own: root.stored.own ?? []
    readonly property var list: [...root.own, ...root.found].filter(g => !(root.stored.hidden ?? []).includes(g.id)).sort((a, b) => (root.played[b.id] ?? 0) - (root.played[a.id] ?? 0) || a.title.localeCompare(b.title))
    readonly property var played: root.stored.played ?? {}

    // What happens while a game runs
    readonly property var during: Object.assign({ quiet: true, fast: true, awake: true, effects: false, stillSuper: true, keepPointer: false }, root.stored.during)

    // Steam's own numbers, gamescope, Minecraft, Wine through Lutris, and what the game itself says
    readonly property bool playing: Object.values(Hypr.windowFacts).some(f => root.isGame(f.ipc))
    readonly property var used: Hypr.windowFacts[Hypr.activeToplevel?.address ?? ""] ?? null
    readonly property bool usedFills: root.fillsScreen(root.used)
    readonly property bool superIsStill: root.during.stillSuper && root.usedFills && (RuntimeState.gameMode || root.isGame(root.used?.ipc))
    readonly property string keepsPointer: root.during.keepPointer && Hypr.monitors.values.length > 1 && root.usedFills && root.isGame(root.used?.ipc) ? Hypr.windowAddress(Hypr.activeToplevel?.address) : ""
    onKeepsPointerChanged: root.holdPointer()
    Component.onCompleted: root.holdPointer()
    property bool looked: false
    readonly property bool settled: kept.settled && Holds.settled
    onSettledChanged: {
        root.takeFromOlderMuda();
        steady.restart();
    }

    onUsedFillsChanged: {
        if (!root.usedFills || root.looked || root.found.length > 0 || root.isGame(root.used?.ipc))
            return;
        root.looked = true;
        root.refresh();
    }

    function holdPointer(): void {
        Hypr.evaluate(`require("utils.windows").tag_only("muda-keeps-pointer", ${Hypr.luaString(root.keepsPointer)})`);
    }

    function isGame(o: var): bool {
        const kind = String(o?.initialClass || o?.class || "");
        return o?.contentType === "game" || /^(steam_app_\w+|gamescope.*|Minecraft.*)$/.test(kind) || (kind !== "" && root.found.some(g => g.class === kind));
    }

    // Many games are no full screen for Hyprland, only a window without a frame as large as the screen
    function fillsScreen(facts: var): bool {
        if (facts?.ipc?.fullscreen > 1)
            return true;
        const mon = Hypr.monitors.values.find(m => m.name === facts?.monitor);
        const [w, h] = facts?.ipc?.size ?? [0, 0];
        return Boolean(mon) && w * h >= 0.99 * mon.width * mon.height / (mon.scale * mon.scale);
    }

    function show(): void {
        root.open = true;
        root.refresh();
        numbers.tell();
    }

    function refresh(): void {
        root.loading = true;
        finder.call([], said => {
            root.loading = false;
            if (!said.ok)
                return;
            root.found = said.games;
            root.detector = said.detector;
        }, null);
    }

    function save(part: var): void {
        kept.change(part);
    }

    function play(game: var): void {
        root.save({ played: Object.assign({}, root.played, { [game.id]: Math.floor(Date.now() / 1000) }) });
        const command = game.source === "Menu" ? Cards.wrap(game.entry, game.command) : Cards.wrap(String(game.command[0] ?? "").split("/").pop(), game.command, "--game", numbers.on);
        AppRun.start(numbers.on ? ["env", `MUDA_GAME=${game.id}`, ...command] : command, game.folder ?? "");
    }

    function add(title: string, program: string): void {
        if (title.trim() !== "" && program.trim() !== "")
            root.save({ own: [...root.own, { id: `own-${Date.now()}`, title: title.trim(), cover: "", icon: "", folder: "", command: [program.trim()], source: "own" }] });
    }

    function remove(game: var): void {
        if (game.source === "own")
            root.save({ own: root.own.filter(g => g.id !== game.id) });
        else
            root.save({ hidden: [...(root.stored.hidden ?? []), game.id] });
    }

    function showHidden(): void {
        root.save({ hidden: [] });
    }

    function setDuring(what: string, on: bool): void {
        root.save({ during: Object.assign({}, root.during, { [what]: on }) });
    }

    onPlayingChanged: steady.restart()

    // Loading screens open and close windows: only what lasts counts
    Timer {
        id: steady

        interval: 3000
        onTriggered: root.playing ? root.begin() : root.end()
    }

    readonly property var ways: Object.assign({
            gameMode: { now: () => RuntimeState.gameMode, set: on => RuntimeState.gameMode = on },
            awake: { now: () => Power.awakeUntil || Power.awakeByHand, set: on => Power.keepAwake(on ? 0 : -1) }
        }, Power.modeWay)

    function begin(): void {
        if (!root.settled || Holds.entered("games"))
            return;
        Holds.hold("games", root.ways, Object.assign({},
            root.during.effects && !RuntimeState.gameMode ? { gameMode: true } : {},
            root.during.fast && Power.hasPerformanceProfile && Power.profile !== "performance" ? { mode: "performance" } : {},
            root.during.awake && !Power.awake ? { awake: true } : {}));
    }

    function end(): void {
        if (root.settled)
            Holds.giveAll("games", root.ways);
    }

    function takeFromOlderMuda(): void {
        const old = root.stored.before;
        if (old === undefined)
            return;
        if (old) {
            Holds.enter("games");
            if (old.effects)
                Holds.take("games", "gameMode", false, true);
            if (old.profile)
                Holds.take("games", "mode", old.profile, "performance");
            if (old.awake)
                Holds.take("games", "awake", false, true);
        }
        root.save({ before: undefined });
    }

    GameNumbers {
        id: numbers

        games: root
    }

    HelperProcess {
        id: finder

        script: `file://${Paths.modules}/games/games.py`
    }

    Kept {
        id: kept

        name: "games"
    }

    Connections {
        target: Power

        function onHasProfilesChanged(): void {
            steady.restart();
        }
    }

    Connections {
        target: Hypr

        function onTold(topic: string, text: string): void {
            if (topic === "event" && text === "games.open")
                root.show();
            else if (topic === "event" && text === "games.numbers")
                numbers.toggle();
        }
    }

    IpcHandler {
        target: "games"

        function open(): void {
            root.show();
        }
    }
}
