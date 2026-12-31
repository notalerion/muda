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
    // Own additions: [{ id, title, cover, command, source: "own" }]
    readonly property var own: root.stored.own ?? []
    readonly property var list: [...root.own, ...root.found].filter(g => !(root.stored.hidden ?? []).includes(g.id)).sort((a, b) => (root.played[b.id] ?? 0) - (root.played[a.id] ?? 0) || a.title.localeCompare(b.title))
    readonly property var played: root.stored.played ?? {}

    // What happens while a game runs
    readonly property var during: Object.assign({ quiet: true, fast: true, awake: true, effects: false }, root.stored.during)

    // Steam's own numbers, gamescope, Minecraft, Wine through Lutris, and what the game itself says
    readonly property bool playing: Object.values(Hypr.windowFacts).some(f => {
        const o = f.ipc;
        const kind = String(o?.initialClass || o?.class || "");
        return o?.contentType === "game" || /^(steam_app_\w+|gamescope.*|Minecraft.*)$/.test(kind) || (kind !== "" && root.found.some(g => g.class === kind));
    })
    readonly property bool settled: kept.settled && Holds.settled
    onSettledChanged: {
        root.takeFromOlderMuda();
        steady.restart();
    }

    function show(): void {
        root.open = true;
        root.refresh();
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
        AppRun.start(game.command, game.folder ?? "");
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
            awake: { now: () => Power.awakeUntil || Power.byHand, set: on => Power.keepAwake(on ? 0 : -1) }
        }, Power.modeWay)

    function begin(): void {
        if (!root.settled || Holds.entered("games"))
            return;
        Holds.hold("games", root.ways, Object.assign({},
            root.during.effects && !RuntimeState.gameMode ? { gameMode: true } : {},
            root.during.fast && Power.canPerform && Power.mode !== "performance" ? { mode: "performance" } : {},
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

        function onHasModesChanged(): void {
            steady.restart();
        }
    }

    Connections {
        target: Hypr

        function onTold(topic: string, text: string): void {
            if (topic === "event" && text === "games.open")
                root.show();
        }
    }

    IpcHandler {
        target: "games"

        function open(): void {
            root.show();
        }
    }
}
