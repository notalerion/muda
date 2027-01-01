// SPDX-License-Identifier: GPL-3.0-or-later
// Why a program plays and nobody hears it, in one sentence, with the press that changes just that.
// New: looked at sound.qml, HeadphonesOut.qml and pavucontrol, which shows levels and gives no reason.
// Looks only while a panel holds it
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Caelestia.I18n

Scope {
    id: root

    property var audio: null
    property var sound: null
    property var names: null
    property var together: null

    readonly property string text: root.why?.text ?? ""
    readonly property string press: root.why?.press ?? ""

    property int holders: 0

    readonly property real softest: 0.01
    readonly property real upTo: 0.4

    readonly property var players: root.holders > 0 ? root.audio?.players ?? [] : []
    readonly property var links: root.players.length === 0 ? [] : Pipewire.linkGroups.values.filter(g => root.players.some(p => p.modelData === g.source))
    readonly property var running: root.links.filter(g => g.state === PwLinkState.Active && g.source?.properties["pulse.corked"] !== "true")
    readonly property var playing: root.players.filter(p => p.modelData?.ready && root.running.some(g => g.source === p.modelData))
    readonly property bool watching: root.playing.length > 0

    readonly property var chosen: root.audio?.sinks.find(d => d.isDefault) ?? null
    readonly property var chosenStopped: !root.watching || root.chosen === null || (root.together?.alongside ?? []).some(d => root.stoppedAt(d) === null) ? null : root.stoppedAt(root.chosen)

    readonly property var why: {
        const silent = root.playing.map(p => root.stopped(p) ?? (root.outputOf(p) === root.chosen ? root.chosenStopped : null));
        return silent.find(Boolean) ?? root.playing.map(p => root.elsewhere(p)).find(Boolean) ?? null;
    }

    function hold(on: bool): void {
        root.holders = Math.max(0, root.holders + (on ? 1 : -1));
    }

    function mend(): void {
        root.why?.run?.();
    }

    function outputOf(program: var): var {
        const reached = root.running.filter(g => g.source === program.modelData).map(g => root.audio.deviceBehind(g.target));
        return root.audio.sinks.find(d => reached.includes(d)) ?? null;
    }

    function stopped(level: var): var {
        if (!level.modelData?.ready)
            return null;
        if (level.muted)
            return {
                text: Tr.tr("%1 is muted").arg(level.name),
                press: Tr.tr("Unmute"),
                run: () => level.toggleMute()
            };
        if (level.volume < root.softest)
            return {
                text: Tr.tr("%1 is turned down to 0").arg(level.name),
                press: Tr.tr("Turn up"),
                run: () => level.setVolume(root.upTo)
            };
        return null;
    }

    function stoppedAt(output: var): var {
        return root.stopped(output) ?? (root.names?.isPlugged(output.id) === false ? root.unplugged(output) : null);
    }

    function unplugged(output: var): var {
        const other = root.audio.sinks.find(d => d !== output && root.names.isPlugged(d.id) === true) ?? null;
        return {
            text: Tr.tr("Nothing is plugged into %1").arg(output.name),
            press: other ? Tr.tr("Play on %1").arg(other.name) : "",
            run: () => other?.use()
        };
    }

    function elsewhere(program: var): var {
        const output = root.outputOf(program);
        if (!output || !root.chosen || output === root.chosen)
            return null;
        return {
            text: Tr.tr("%1 plays on %2").arg(program.name).arg(output.name),
            press: Tr.tr("Play on %1").arg(root.chosen.name),
            run: () => root.sound.move(program.id, "")
        };
    }

    PwObjectTracker {
        objects: root.links
    }
}
