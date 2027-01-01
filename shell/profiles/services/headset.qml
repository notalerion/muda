// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at sound.qml, and at the switch of WirePlumber (headset.py).
// Which way a Bluetooth headset runs: best sound, or for calls with its microphone; and the codec of all that plays over Bluetooth.
// Nothing runs without one
import QtQuick
import Quickshell
import Caelestia.I18n

Scope {
    id: root

    property var audio: null
    // [{ card, index, name, nodes, choice, now, used, settled }], only those that know both ways
    property var headsets: []
    // [{ card, index, nodes, codec, codecs, choice, settled }], everything that plays over Bluetooth
    property var players: []
    // The microphone of the computer, "" without one
    property string microphone: ""
    property string error: ""

    readonly property var choices: [
        {
            text: Tr.tr("By itself"),
            value: "auto"
        },
        {
            text: Tr.tr("Best sound"),
            value: "sound"
        },
        {
            text: Tr.tr("For calls, with microphone"),
            value: "calls"
        }
    ]

    // What PipeWire calls them, https://gitlab.freedesktop.org/pipewire/pipewire/-/blob/1.6.12/spa/plugins/bluez5/codec-loader.c
    readonly property var codecs: ({
            ldac: [Tr.tr("Best sound"), "LDAC"],
            aptx_hd: [Tr.tr("Very good sound"), "aptX HD"],
            aptx: [Tr.tr("Good sound"), "aptX"],
            aac: [Tr.tr("Good sound"), "AAC"],
            opus_g: [Tr.tr("Good sound"), "Opus"],
            lc3: [Tr.tr("Good sound"), "LC3"],
            sbc_xq: [Tr.tr("Good sound"), "SBC-XQ"],
            sbc: [Tr.tr("Most stable"), "SBC"],
            aptx_ll: [Tr.tr("Least delay"), "aptX LL"],
            faststream: [Tr.tr("Least delay"), "FastStream"]
        })

    // The one that is heard now, null when the sound goes elsewhere
    readonly property var worn: root.of(root.audio?.sinks.find(d => d.isDefault)?.id ?? "")
    readonly property bool offersOther: root.microphone !== "" && root.worn !== null && root.isBorrowed(root.worn)

    // Each change of the way makes new nodes, so nothing else has to be watched
    readonly property string nodes: [...(root.audio?.sinks ?? []), ...(root.audio?.sources ?? [])].filter(d => d.id.startsWith("bluez_")).map(d => `${d.modelData?.id} ${d.isDefault}`).join()

    onNodesChanged: root.read()

    function of(node: string): var {
        return root.headsets.find(h => h.nodes.includes(node)) ?? null;
    }

    function player(node: string): var {
        return root.players.find(p => p.nodes.includes(node)) ?? null;
    }

    function codecText(codec: string): string {
        return (root.codecs[codec] ?? [codec.replace(/_/g, " ").toUpperCase()]).join(", ");
    }

    function codecName(codec: string): string {
        return root.codecs[codec]?.[1] ?? root.codecText(codec);
    }

    function codecNow(player: var): string {
        if (!player)
            return "";
        return player.codec !== "" ? root.codecText(player.codec) : Tr.tr("Counts again after the call");
    }

    // Empty where there is nothing to choose
    function codecChoices(player: var): var {
        if (!player || player.codecs.length < 2)
            return [];
        return [
            {
                text: Tr.tr("By itself"),
                value: "auto"
            },
            ...player.codecs.map(codec => ({
                        text: root.codecText(codec),
                        value: codec
                    }))
        ];
    }

    function isBorrowed(headset: var): bool {
        return headset.choice === "auto" && headset.now === "calls" && headset.used;
    }

    function state(headset: var): string {
        if (!headset)
            return "";
        if (root.isBorrowed(headset))
            return Tr.tr("Lower quality while its microphone is in use");
        return headset.now === "calls" ? Tr.tr("Now for calls: lower quality, with microphone") : headset.now === "sound" ? Tr.tr("Now with the best sound") : "";
    }

    function look(): void {
        if (root.nodes !== "" || root.players.length > 0)
            root.read();
    }

    function read(): void {
        const settled = list => list.filter(d => d.settled).map(d => d.index).join();
        helper.call(["look", settled(root.headsets), settled(root.players)], root.take, null);
    }

    function chooseCodec(card: string, choice: string): void {
        root.error = "";
        root.players = root.players.map(p => p.card === card ? Object.assign({}, p, { choice }) : p);
        helper.call(["codec", card, choice], root.take, null);
    }

    function choose(card: string, choice: string): void {
        root.error = "";
        root.headsets = root.headsets.map(h => h.card === card ? Object.assign({}, h, { choice }) : h);
        helper.call(["choose", card, choice], root.take, null);
    }

    function useOther(): void {
        root.error = "";
        helper.call(["other"], root.take, null);
    }

    function take(said: var): void {
        if (!said.ok) {
            root.error = said.error;
            return;
        }
        if (said.failed)
            root.error = said.failed.now !== "" ? Tr.tr("%1 brought no sound. %2 is in use again").arg(root.codecName(said.failed.wanted)).arg(root.codecName(said.failed.now)) : Tr.tr("%1 brought no sound. Turn the headphones off and on again").arg(root.codecName(said.failed.wanted));
        root.headsets = said.headsets;
        root.players = said.players;
        root.microphone = said.microphone;
    }

    HelperProcess {
        id: helper

        script: "headset.py"
    }
}
