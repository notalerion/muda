// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at automute-alsa-routes.lua of WirePlumber 0.5.21, which mutes instead; Quickshell.Services.Pipewire has no ports
import QtQuick
import Quickshell
import Caelestia.Services
import qs.pieces
import qs.profiles.services

Scope {
    id: root

    required property bool playing
    readonly property bool listening: root.playing && !root.asleep && !devicesComeBack.running

    property bool asleep: false
    // { card, port, others } of the headphones in use, null while the sound goes elsewhere
    property var worn: null

    signal left

    readonly property var portTypes: ["Headphones", "Headset"]
    readonly property var formFactors: ["headphone", "headset"]

    function wornIn(info: var, sinks: var, cards: var): var {
        const sink = sinks.find(s => s.name === info.default_sink_name);
        const card = cards.find(c => c.name === sink?.properties["device.name"]);
        if (!card)
            return null;
        const port = card.ports?.[sink.active_port];
        const onHead = root.portTypes.includes(port?.type) || root.formFactors.includes(sink.properties["device.form_factor"]);
        if (!onHead || port?.availability === "not available")
            return null;
        return {
            card: card.index,
            port: sink.active_port,
            others: cards.filter(c => c !== card).map(c => c.index)
        };
    }

    // When the sound system starts anew every card gets a new index: then nobody took anything off
    function isGone(worn: var, cards: var): bool {
        const card = cards.find(c => c.index === worn.card);
        if (card)
            return card.ports?.[worn.port]?.availability === "not available";
        return cards.some(c => worn.others.includes(c.index));
    }

    function look(): void {
        looker.call(["LC_ALL=C.UTF-8", "sh", "-c", "printf '[' && pactl -f json info && printf ',' && pactl -f json list sinks && printf ',' && pactl -f json list cards && printf ']'"], said => root.read(said.text));
    }

    function read(text: string): void {
        if (!root.listening)
            return;
        const answer = Json.read(text, null);
        if (!answer) {
            root.worn = null;
            return;
        }
        const [info, sinks, cards] = answer;
        const gone = root.worn !== null && root.isGone(root.worn, cards);
        root.worn = root.wornIn(info, sinks, cards);
        if (gone)
            root.left();
    }

    onListeningChanged: {
        root.worn = null;
        SoundEvents.listen("headphones", root.listening);
        if (root.listening)
            root.look();
    }

    Connections {
        target: root.listening ? SoundEvents : null

        function onBegan(): void {
            root.worn = null;
            root.look();
        }

        function onHappened(line: string): void {
            if (/ on (card|sink|server) /.test(line))
                root.look();
        }
    }

    HelperProcess {
        id: looker

        script: "env"
        text: true
    }

    Timer {
        id: devicesComeBack

        interval: 10000
    }

    Connections {
        target: SessionManager

        function onAboutToSleep(): void {
            root.asleep = true;
        }

        function onResumed(): void {
            devicesComeBack.restart();
            root.asleep = false;
        }
    }
}
