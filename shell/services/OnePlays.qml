// SPDX-License-Identifier: GPL-3.0-or-later
// Only one plays at a time: who begins pauses the one before, and in the next silence that one goes on.
// New: looked at playerctld (knows only which one was last), policy-role-based of WirePlumber (lowers or corks by role, which
// players do not name) and https://specifications.freedesktop.org/mpris-spec/latest/ (PlaybackStatus, CanPause, CanPlay)
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.services
import qs.utils

Scope {
    id: root

    // The Turns of Players.qml: { modelData, here, playing, steady }
    required property var everyTurn
    // The shell has just started: what is found playing did not begin now
    required property var isEarly

    readonly property bool on: kept.values.on
    readonly property int longestWait: 30 * 60000
    readonly property int shortCall: 2000

    // Paused by us, the last one at the end: [{ player, by, at, piece, position }]; player and by are names on the bus, by is "" for a call
    property var waiting: []
    property var woken: []
    // Pairs of names that somebody wants to hear at once, until both are silent
    property var wanted: []

    readonly property var callers: root.on ? root.talking(Audio.streams) : []
    property bool calling: false

    function setOn(on: bool): void {
        kept.change({ on });
    }

    function programOf(stream: PwNode): string {
        return stream.properties["application.process.id"] || stream.properties["application.name"] || "";
    }

    // Who hears the microphone and is heard; a recorder is not heard, a filter is no program
    function talking(streams: var): var {
        const programs = streams.filter(s => s?.ready && !s.properties["node.link-group"] && root.programOf(s) !== "");
        const hearing = programs.filter(s => s.type === PwNodeType.AudioInStream && s.properties["stream.capture.sink"] !== "true").map(root.programOf);
        return programs.filter(s => s.type === PwNodeType.AudioOutStream && hearing.includes(root.programOf(s)));
    }

    function nameOf(turn: var): string {
        return turn.modelData?.dbusName ?? "";
    }

    function turnOf(name: string): var {
        return root.everyTurn.find(t => root.nameOf(t) === name) ?? null;
    }

    // One program can stand on the bus twice, itself and through playerctld or its browser
    function isSame(a: var, b: var): bool {
        return Boolean(a.modelData?.trackTitle) && a.modelData.trackTitle === b.modelData?.trackTitle;
    }

    function areWanted(a: string, b: string): bool {
        return root.wanted.some(pair => pair.includes(a) && pair.includes(b));
    }

    function pauseFor(by: string, others: var): void {
        const heard = others.filter(t => t.here && t.playing && t.steady && t.modelData?.canPause);
        const names = heard.map(root.nameOf);
        root.waiting = [...root.waiting.filter(w => !names.includes(w.player)), ...heard.map(t => ({
                        player: root.nameOf(t),
                        by: by,
                        at: Date.now(),
                        piece: t.modelData.uniqueId,
                        position: NaN
                    }))];
        heard.forEach(t => t.modelData.pause());
    }

    function began(turn: var): void {
        const name = root.nameOf(turn);
        const byUs = root.woken.includes(name);
        root.woken = root.woken.filter(n => n !== name);
        if (root.on && !byUs && turn.here)
            root.pauseFor(name, root.everyTurn.filter(t => t !== turn && !root.isSame(t, turn) && !root.areWanted(root.nameOf(t), name)));
    }

    function turned(turn: var): void {
        if (!root.on)
            return;
        const name = root.nameOf(turn);
        if (!turn.playing) {
            root.woken = root.woken.filter(n => n !== name);
            silence.restart();
            return;
        }
        const entry = root.waiting.find(w => w.player === name);
        if (!entry)
            return;
        root.waiting = root.waiting.filter(w => w !== entry);
        if (root.turnOf(entry.by)?.playing)
            root.wanted = [...root.wanted, [name, entry.by]];
    }

    function stopped(turn: var): void {
        if (!root.on)
            return;
        const name = root.nameOf(turn);
        root.waiting = root.waiting.map(w => w.player === name ? Object.assign({}, w, { position: turn.modelData.position }) : w);
        silence.restart();
    }

    function isUntouched(entry: var): bool {
        const player = root.turnOf(entry.player)?.modelData;
        if (!player || player.isPlaying || !player.canPlay || player.uniqueId !== entry.piece)
            return false;
        const moved = player.positionSupported && Math.abs(player.position - entry.position) > 1;
        return !moved && Date.now() - entry.at < root.longestWait;
    }

    function goOn(): void {
        if (root.calling || root.callers.length > 0 || root.everyTurn.some(t => t.here && (t.playing || t.steady)))
            return;
        root.wanted = [];
        const ready = root.waiting.filter(root.isUntouched);
        const by = ready[ready.length - 1]?.by;
        const next = ready.filter(w => w.by === by).map(w => w.player);
        root.waiting = ready.filter(w => w.by !== by);
        root.woken = next;
        next.forEach(name => root.turnOf(name).modelData.play());
    }

    function forget(): void {
        silence.stop();
        root.waiting = [];
        root.woken = [];
        root.wanted = [];
    }

    onOnChanged: {
        root.forget();
        root.calling = false;
    }
    onCallersChanged: {
        if (root.on && root.callers.length === 0)
            silence.restart();
    }
    onEveryTurnChanged: {
        if (root.on)
            silence.restart();
    }

    Timer {
        id: silence

        interval: 500
        onTriggered: root.goOn()
    }

    Timer {
        interval: root.shortCall
        running: root.on && root.callers.length > 0 !== root.calling
        onTriggered: {
            root.calling = !root.calling;
            if (!root.calling)
                silence.restart();
            else if (!root.isEarly())
                root.pauseFor("", root.everyTurn.filter(t => t.modelData && !root.callers.some(s => StopAfter.belongs(s, t.modelData))));
        }
    }

    Kept {
        id: kept

        name: "one-plays"
        standards: ({ on: false })
    }
}
