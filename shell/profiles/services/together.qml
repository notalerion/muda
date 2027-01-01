// SPDX-License-Identifier: GPL-3.0-or-later
// Plays on several outputs at once. The chosen output stays the chosen one: WirePlumber puts the combined one
// before it, as it does with the equaliser, and without this program the sound goes to the chosen one alone.
// From: https://docs.pipewire.org/page_module_combine_stream.html
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services
import qs.utils
import Caelestia.I18n
import "equaliser.js" as Sums

Scope {
    id: root

    property var audio: null
    property var names: null
    property string error: ""

    readonly property var present: root.audio?.sinks.map(d => d.id) ?? []
    readonly property string main: root.audio?.sinks.find(d => d.isDefault)?.id ?? ""
    readonly property var others: root.main === "" ? [] : root.audio.sinks.filter(d => !d.isDefault)
    readonly property var chosen: kept.values.outputs
    readonly property var alongside: root.chosen.includes(root.main) ? root.others.filter(d => root.chosen.includes(d.id)) : []

    // The outputs that sounded last, the main one first
    property var sounding: []

    function isOn(id: string): bool {
        return root.alongside.some(d => d.id === id);
    }

    function title(name: string): string {
        return Tr.tr("Also play on %1").arg(name);
    }

    function setOn(id: string, on: bool): void {
        root.error = "";
        const before = root.chosen.includes(root.main) ? root.chosen : [root.main];
        const next = [...before.filter(each => each !== id), ...(on ? [id] : [])];
        kept.change({ outputs: next.length > 1 ? next : [] });
        if (on && Audio.muted)
            root.silence(id);
        else if (on)
            root.sound(id);
    }

    function silence(id: string): void {
        Audio.setStreamMuted(root.audio.device(id)?.modelData ?? null, true);
        kept.change({ silencedWithFirst: [...new Set([...kept.values.silencedWithFirst, id])] });
    }

    function sound(id: string): void {
        Audio.setStreamMuted(root.audio.device(id)?.modelData ?? null, false);
        root.forgetSilenced(id);
    }

    function forgetSilenced(id: string): void {
        if (kept.values.silencedWithFirst.includes(id))
            kept.change({ silencedWithFirst: kept.values.silencedWithFirst.filter(each => each !== id) });
    }

    function passSilenceOn(former: string, first: string): void {
        if (former !== first && kept.values.silencedWithFirst.includes(first))
            kept.change({ silencedWithFirst: [...kept.values.silencedWithFirst.filter(each => each !== first), former] });
    }

    // WirePlumber goes on in the output chosen last that is there, before the shell can answer:
    // /usr/share/wireplumber/scripts/default-nodes/state-default-nodes.lua
    function standBehindTheFirst(): void {
        if (root.main !== "" && !root.chosen.includes(root.main)) {
            if (kept.values.inARow.length > 0)
                kept.change({ inARow: [] });
            return;
        }
        const row = [root.main, ...root.alongside.map(d => d.id)];
        if (root.alongside.length === 0 || row.every(id => kept.values.inARow.includes(id)))
            return;
        kept.change({ inARow: row });
        for (const id of [...row].reverse())
            root.audio.setSink(id);
    }

    onPresentChanged: root.goOnInWhatIsLeft()
    onMainChanged: {
        root.goOnInWhatIsLeft();
        Qt.callLater(root.standBehindTheFirst);
    }
    onAlongsideChanged: {
        root.goOnInWhatIsLeft();
        Qt.callLater(root.standBehindTheFirst);
        root.tellTheKeys();
        Sent.hold("outputs alongside", root.tellTheKeys);
    }

    function goOnInWhatIsLeft(): void {
        const left = root.sounding.filter(id => root.present.includes(id));
        if (left.length > 0 && left[0] !== root.sounding[0]) {
            root.passSilenceOn(root.sounding[0], left[0]);
            root.sounding = left;
            root.audio.setSink(left[0]);
        } else if (root.main !== "") {
            if (root.sounding.length > 1 && root.chosen.includes(root.main))
                root.passSilenceOn(root.sounding[0], root.main);
            root.sounding = [root.main, ...root.alongside.map(d => d.id)];
        }
    }

    function tellTheKeys(): void {
        Hypr.extras.message(`eval _G._muda_outputs_alongside = { ${root.alongside.map(d => d.modelData.id).join(", ")} }`);
    }

    Binding {
        target: Audio
        property: "alongside"
        value: root.alongside.map(d => d.modelData)
    }

    Variants {
        model: root.alongside

        QtObject {
            id: joined

            required property var modelData
            readonly property var node: joined.modelData?.modelData ?? null
            readonly property bool bothReady: Boolean(joined.node?.ready && Audio.sink?.ready)
            readonly property bool firstMuted: Boolean(Audio.sink?.audio?.muted)
            readonly property bool muted: Boolean(joined.node?.audio?.muted)

            onBothReadyChanged: joined.goWithTheFirst()
            onFirstMutedChanged: joined.goWithTheFirst()
            Component.onCompleted: joined.goWithTheFirst()
            onMutedChanged: {
                if (joined.bothReady && !joined.muted)
                    root.forgetSilenced(joined.modelData.id);
            }

            function goWithTheFirst(): void {
                if (!joined.bothReady)
                    return;
                if (joined.firstMuted && !joined.muted)
                    root.silence(joined.modelData.id);
                else if (!joined.firstMuted && kept.values.silencedWithFirst.includes(joined.modelData.id))
                    root.sound(joined.modelData.id);
            }
        }
    }

    Kept {
        id: kept

        name: "outputs-together"
        folder: Paths.state
        standards: ({ outputs: [], silencedWithFirst: [], inARow: [] })
    }

    function positions(id: string): string {
        const socket = root.names?.all.find(s => s.id === id && s.now);
        return socket ? (Sums.placesOf(socket.map) ?? ["FL", "FR"]).join(" ") : "";
    }

    // The main stream has no target of its own, so WirePlumber leads it on through the equaliser of that output;
    // the others stand outside the group and get the equaliser of theirs
    function config(main: string, positions: string, others: var): string {
        const text = JSON.stringify;
        const group = text(`muda-both-${main}`);
        const stream = (id, props) => `{ matches = [ { node.name = ${text(id)} } ] actions = { create-stream = { node.name = ${text(`muda-both-out.${id}`)} ${props} } } }`;
        return `  { name = libpipewire-module-combine-stream args = {
    combine.mode = sink combine.latency-compensate = true
    node.name = ${text(`muda-both.${main}`)} node.description = "Several outputs" node.link-group = ${group}
    combine.props = {
      media.class = Audio/Sink audio.position = [ ${positions} ]
      filter.smart = true filter.smart.name = ${text(`muda-both.${main}`)} filter.smart.target = { node.name = ${text(main)} }
      priority.session = 0 state.restore-props = false
    }
    stream.props = { node.dont-reconnect = false state.restore-props = false state.restore-target = false }
    stream.rules = [
      ${stream(main, "target.object = \"-1\"")}
      ${others.map(id => stream(id, `target.object = ${text(id)} node.link-group = ${text(`muda-both-out-${id}`)} node.dont-fallback = true node.linger = true`)).join("\n      ")}
    ]
  } }`;
    }

    readonly property string wanted: {
        const positions = root.alongside.length > 0 ? root.positions(root.main) : "";
        return positions === "" ? "" : JSON.stringify([root.main, positions, root.alongside.map(d => d.id).sort()]);
    }

    Instantiator {
        model: ScriptModel {
            values: root.wanted === "" ? [] : [root.wanted]
        }

        delegate: FilterProgram {
            required property string modelData

            folder: "muda-both"
            subject: modelData
            module: root.config(...JSON.parse(modelData))
            onGaveUp: root.error = Tr.tr("The outputs cannot play together; the sound goes on in the first one")
        }
    }
}
