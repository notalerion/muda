// SPDX-License-Identifier: GPL-3.0-or-later
// All games in one place (modules/games finds them), and quiet and speed while one runs.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.services

Scope {
    id: root

    property var system: null
    property var notifications: null
    property var power: null
    // Starts a program: start(command, folder)
    property var start: null
    property var tr: text => text

    property bool open: false
    property bool loading: false
    // Without rgd only games with an entry in the menu are found
    property bool detector: true
    property var found: []
    property var stored: ({})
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
    property bool settled: false

    function show(): void {
        root.open = true;
        root.refresh();
    }

    function refresh(): void {
        if (!finder.running)
            finder.running = root.loading = true;
    }

    function save(part: var): void {
        root.stored = Object.assign({ version: 1 }, root.stored, part);
        file.setText(JSON.stringify(root.stored, null, 2));
    }

    function play(game: var): void {
        root.save({ played: Object.assign({}, root.played, { [game.id]: Math.floor(Date.now() / 1000) }) });
        root.start?.(game.command, game.folder ?? "");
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

    onPlayingChanged: change.restart()

    // Loading screens open and close windows: only what lasts counts
    Timer {
        id: change

        interval: 3000
        onTriggered: root.playing ? root.begin() : root.end()
    }

    // `before` is on the disk, so a shell that ends in between still puts everything back. Only what
    // this changed is in it
    function begin(): void {
        if (root.stored.before || !root.settled)
            return;
        const before = {};
        if (root.during.quiet && root.notifications && !root.notifications.dnd) {
            before.quiet = true;
            root.notifications.toggleDnd();
        }
        if (root.during.effects && root.system && !root.system.gameMode) {
            before.effects = true;
            root.system.toggleGameMode();
        }
        if (root.during.fast && root.power?.hasPerformanceProfile && root.power.profile !== "performance") {
            before.profile = root.power.profile;
            root.power.setProfile("performance");
        }
        if (root.during.awake && root.power && !root.power.awake) {
            before.awake = true;
            root.power.keepAwake(0);
        }
        root.save({ before });
    }

    function end(): void {
        const before = root.stored.before;
        if (!before || !root.settled)
            return;
        if (before.quiet && root.notifications?.dnd)
            root.notifications.toggleDnd();
        if (before.effects && root.system?.gameMode)
            root.system.toggleGameMode();
        if (before.profile && root.power?.profile === "performance")
            root.power.setProfile(before.profile);
        if (before.awake)
            root.power?.keepAwake(-1);
        root.save({ before: null });
    }

    Process {
        id: finder

        command: ["python3", `${String(Quickshell.env("MUDA_MODULES_ROOT") || "") || Quickshell.shellPath("../modules")}/games/games.py`]
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                try {
                    const said = JSON.parse(text);
                    root.found = said.games;
                    root.detector = said.detector;
                } catch (e) {}
            }
        }
    }

    FileView {
        id: file

        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/games.json`
        atomicWrites: true
        printErrors: false
        onLoaded: {
            if (root.settled)
                return;
            try {
                const read = JSON.parse(text());
                if (read && typeof read === "object")
                    root.stored = read;
            } catch (e) {}
            root.settled = true;
            change.restart();
        }
        onLoadFailed: root.settled = true
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "custom" && event.data === "muda-shell>>event>>games.open")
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
