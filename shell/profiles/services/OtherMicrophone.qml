// SPDX-License-Identifier: GPL-3.0-or-later
// Another microphone took over by itself: says so while a program records, and keeps it muted when the one before was.
// New: looked at default-nodes/*.lua and linking/*.lua of WirePlumber 0.5.21, which choose and say nothing; HeadphonesOut.qml is for outputs
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Caelestia.I18n

Scope {
    id: root

    required property var audio

    readonly property var microphones: root.audio.sources
    readonly property var ready: root.microphones.filter(d => d.modelData?.ready && d.modelData.audio)
    readonly property string inUse: root.microphones.find(d => d.isDefault)?.id ?? ""
    // Empty while the chosen one is away
    readonly property string chosen: Pipewire.preferredDefaultAudioSource?.name ?? ""
    readonly property var muted: root.ready.map(d => [d.id, d.muted])
    // { program: [microphone] }
    readonly property var heard: {
        const found = {};
        for (const { program, microphone } of root.audio.listeners)
            found[program] = [...(found[program] ?? []), microphone.id];
        return found;
    }

    // { inUse, known, heard } as it stood before the change that is under way, null until the first look
    property var before: null
    property string lastChosen: ""
    property string byHand: ""
    property var wasMuted: ({})
    property var silenced: []

    function table(pairs: var): var {
        return Object.assign({}, ...pairs.map(([key, value]) => ({ [key]: value })));
    }

    function device(id: string): var {
        return root.microphones.find(d => d.id === id) ?? null;
    }

    function programMoves(): var {
        return Object.entries(root.before?.heard ?? {}).map(([program, old]) => {
            const now = root.heard[program] ?? [];
            return {
                from: old.find(id => !now.includes(id)),
                to: now.find(id => !old.includes(id))
            };
        }).filter(root.isByItself);
    }

    function isByItself(move: var): bool {
        const changed = root.before.inUse !== root.inUse || !root.device(move.from);
        return Boolean(move.from && move.to) && move.from !== move.to && move.to !== root.byHand && changed;
    }

    function follow(): void {
        root.keepMuted();
        soon.restart();
    }

    function keepMuted(): void {
        if (root.before) {
            const moves = [
                {
                    from: root.before.inUse,
                    to: root.inUse
                }
            ].filter(root.isByItself).concat(root.programMoves());
            const quiet = moves.filter(m => root.wasMuted[m.from]).map(m => m.to);
            root.silenced = [...new Set([...root.silenced, ...quiet])];
        }
        root.ready.filter(d => root.silenced.includes(d.id) && !d.muted).forEach(d => d.toggleMute());
    }

    function settle(): void {
        const move = root.programMoves()[0];
        if (move || (root.before && root.before.inUse !== root.inUse))
            notices.takeBack("microphone");
        if (move)
            root.tell(move);

        const recording = root.audio.streams.filter(s => !s.plays && s.modelData).map(s => root.audio.programOf(s.modelData));
        const waiting = Object.entries(root.before?.heard ?? {}).filter(([program]) => recording.includes(program));
        root.before = {
            inUse: root.inUse || (root.before?.inUse ?? ""),
            known: root.microphones.map(d => d.id),
            heard: Object.assign(root.table(waiting), root.heard)
        };
        root.byHand = "";
        root.silenced = root.silenced.filter(id => root.device(id) && !root.ready.some(d => d.id === id));
    }

    function tell(move: var): void {
        const now = root.device(move.to);
        const old = root.device(move.from);
        notices.tell(Tr.tr("Another microphone is in use"), (now.muted ? Tr.tr("Now it is %1, and it is muted") : Tr.tr("Now it is %1")).arg(now.name), "audio-input-microphone", {
            about: "microphone",
            buttons: old ? [["back", Tr.tr("Back to %1").arg(old.name)]] : [],
            pressed: key => {
                if (key === "back")
                    root.device(move.from)?.use();
            }
        });
    }

    onInUseChanged: root.follow()
    onHeardChanged: root.follow()

    onChosenChanged: {
        if (root.chosen === "")
            return;
        const cameBack = root.chosen === root.lastChosen || !root.before?.known.includes(root.chosen);
        if (!cameBack)
            root.byHand = root.chosen;
        root.lastChosen = root.chosen;
        soon.restart();
    }

    // The stored mute comes after the device: https://gitlab.freedesktop.org/pipewire/wireplumber/-/blob/0.5.21/src/scripts/device/apply-routes.lua
    onMutedChanged: {
        root.wasMuted = Object.assign({}, root.wasMuted, root.table(root.muted));
        if (root.silenced.length === 0)
            return;
        root.keepMuted();
        if (!soon.running)
            soon.start();
    }

    Component.onCompleted: soon.start()

    Notices {
        id: notices

        app: "Muda"
    }

    Timer {
        id: soon

        interval: 1000
        onTriggered: root.settle()
    }
}
