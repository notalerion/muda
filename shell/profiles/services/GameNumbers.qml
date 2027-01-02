// SPDX-License-Identifier: GPL-3.0-or-later
// The numbers over a game and its limit of frames, for games.qml. New: modules/games/numbers.py says what was looked at
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import qs.modules.look
import qs.pieces
import qs.services
import qs.utils

Scope {
    id: root

    required property var games

    // MangoHud is installed; `both`: its part for games of 32 bits too
    property bool there: false
    property bool both: true
    property bool asked: false
    property bool toldOn: false

    readonly property var stored: root.games.stored.numbers ?? {}
    readonly property string show: root.shows.some(s => s.id === root.stored.show) ? root.stored.show : "off"
    // { game: frames each second, or "screen" }
    readonly property var limits: root.stored.limits ?? {}
    // [{ id, entry, folder }]
    readonly property var without: root.stored.without ?? []
    readonly property bool wanted: root.show !== "off" || Object.keys(root.limits).length > 0
    readonly property bool on: root.wanted && root.there
    property bool hidden: false

    readonly property var shows: [
        { id: "off", name: Tr.tr("Off") },
        { id: "frames", name: Tr.tr("Frames only") },
        { id: "parts", name: Tr.tr("With processor and graphics card") },
        { id: "all", name: Tr.tr("All") }
    ]
    readonly property string note: !root.asked ? "" : !root.there ? Tr.tr("Needs the package %1.").arg("mangohud") : [Tr.tr("Counts from the next start of a game. Steam, Lutris and Heroic have to be started again too."), root.both ? "" : Tr.tr("Games of 32 bits also need the package %1.").arg("lib32-mangohud")].filter(Boolean).join(" ")

    // The game whose window was used last, and what its launcher calls it
    property string now: ""
    property var known: ({})
    readonly property string usedWindow: Hypr.activeToplevel?.address ?? ""

    // Frames each second of the game, -1 while none says it
    readonly property int fps: watcher.running ? watcher.fps : -1
    property int watchers: 0

    readonly property int screenRate: Math.round(Hypr.focusedMonitor?.lastIpcObject?.refreshRate ?? 60)
    readonly property int limit: root.limits[root.now] === "screen" ? root.screenRate : Number(root.limits[root.now] ?? 0)
    readonly property string wish: JSON.stringify({
        on: root.wanted,
        show: root.show,
        hidden: root.hidden,
        limit: root.limit,
        watched: root.watchers > 0,
        without: root.without,
        look: {
            back: String(Look.bg),
            text: String(Look.fg),
            ink: String(Look.accent),
            corner: Look.small,
            scale: Hypr.focusedMonitor?.scale ?? 1,
            fonts: [].concat(Look.values.fonts?.labels ?? Look.values.fonts?.text ?? Look.font)
        }
    })

    function save(part: var): void {
        root.games.save({ numbers: Object.assign({}, root.stored, part) });
    }

    function setShow(id: string): void {
        root.hidden = false;
        root.save({ show: id });
    }

    function toggle(): void {
        if (root.show === "off")
            root.setShow("frames");
        else
            root.hidden = !root.hidden;
    }

    function setLimit(id: string, limit: var): void {
        const kept = Object.assign({}, root.limits);
        delete kept[id];
        root.save({ limits: limit ? Object.assign(kept, { [id]: limit }) : kept });
    }

    function isLeftOut(id: string): bool {
        return root.without.some(g => g.id === id);
    }

    function leaveOut(game: var, out: bool): void {
        const others = root.without.filter(g => g.id !== game.id);
        root.save({ without: out ? [...others, { id: game.id, entry: game.entry ?? "", folder: game.folder ?? "" }] : others });
    }

    function watch(wanted: bool): void {
        root.watchers = Math.max(0, root.watchers + (wanted ? 1 : -1));
    }

    function tell(): void {
        if (!root.games.settled)
            return;
        root.toldOn = root.wanted;
        writer.call(["write"], said => {
            if (!said.ok)
                return;
            root.asked = true;
            root.there = said.there;
            root.both = said.both;
            Cards.games = said.ids;
        }, null, root.wish);
    }

    function tellIfUsed(): void {
        if (root.wanted || root.toldOn)
            Qt.callLater(root.tell);
    }

    function gameOf(key: string): string {
        const [kind, ...rest] = key.split(":");
        const name = rest.join(":");
        const says = {
            steam: g => /steam/i.test(g.source) && g.command.some(w => new RegExp(`(^|\\D)${name}$`).test(w)),
            heroic: g => g.command.some(w => w.startsWith("heroic:") && w.split(/[\/=&?]/).includes(name)),
            name: g => g.title === name,
            muda: g => g.id === name
        };
        const fits = says[kind];
        return fits ? root.games.list.find(fits)?.id ?? "" : "";
    }

    function lookAtWindow(): void {
        const window = Hypr.windowFacts[root.usedWindow]?.ipc;
        if (!root.on || Object.keys(root.limits).length === 0 || !window?.pid)
            return;
        const kind = String(window.initialClass || window.class || "");
        const steam = kind.match(/^steam_app_(\d+)$/);
        const menu = root.games.list.find(g => g.class !== "" && g.class === kind);
        if (menu)
            root.now = menu.id;
        else if (steam)
            root.now = root.gameOf(`steam:${steam[1]}`);
        else if (window.pid in root.known)
            root.takeKey(root.known[window.pid]);
        else
            asker.call(["who", String(window.pid)], said => {
                const alive = Object.values(Hypr.windowFacts).map(f => String(f.ipc?.pid));
                const known = Object.keys(root.known).filter(pid => alive.includes(pid)).reduce((all, pid) => Object.assign(all, { [pid]: root.known[pid] }), {});
                root.known = Object.assign(known, { [window.pid]: said.key ?? "" });
                root.takeKey(said.key ?? "");
            }, null);
    }

    // A window that is no game leaves the game in the background as it is
    function takeKey(key: string): void {
        if (key !== "")
            root.now = root.gameOf(key);
    }

    onWishChanged: root.tellIfUsed()
    onUsedWindowChanged: Qt.callLater(root.lookAtWindow)
    onLimitsChanged: Qt.callLater(root.lookAtWindow)
    onOnChanged: {
        if (root.on && root.games.found.length === 0)
            root.games.refresh();
    }

    Connections {
        target: root.games

        function onSettledChanged(): void {
            root.tellIfUsed();
        }

        function onFoundChanged(): void {
            Qt.callLater(root.lookAtWindow);
        }
    }

    HelperProcess {
        id: writer

        script: `file://${Paths.modules}/games/numbers.py`
        latest: true
    }

    HelperProcess {
        id: asker

        script: `file://${Paths.modules}/games/numbers.py`
    }

    Process {
        id: watcher

        property int fps: -1

        running: root.watchers > 0 && root.on && root.show !== "off" && !root.hidden
        command: ["sh", "-c", 'if [ -x "$1" ]; then BLOOD_THREADS=1 exec "$1" fps-watch; fi; exec python3 -IB "$2" watch', "sh", Paths.pulse, `${Paths.modules}/games/numbers.py`]
        stdout: SplitParser {
            onRead: text => watcher.fps = Json.read(text, watcher, "games").fps
        }
        onRunningChanged: watcher.fps = -1
    }
}
