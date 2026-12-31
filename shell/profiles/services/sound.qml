// SPDX-License-Identifier: GPL-3.0-or-later
// Sound beyond volume (sound.py): where each program plays, balance, test, devices that are not allowed.
// Reads only while a page holds it.
import QtQuick
import Quickshell
import Caelestia.I18n

Scope {
    id: root

    property var devices: []
    property var off: []
    property var streams: []
    // Volume of system sounds: { volume, muted }, null when unknown
    property var events: null
    property string error: ""
    readonly property bool testing: tester.busy
    // The device whose page is open
    property string shown: ""
    // The lists of the audio service: when they change, there is something to read
    property var audio: null
    property int holders: 0

    function hold(on: bool): void {
        root.holders = Math.max(0, root.holders + (on ? 1 : -1));
        if (on)
            root.refresh();
    }

    function device(id: string): var {
        return root.devices.find(d => d.id === id) ?? null;
    }

    function stream(id: string): var {
        return root.streams.find(s => s.id === id) ?? null;
    }

    function format(fact: var): string {
        return !fact ? "" : [Tr.tr("%1 channels").arg(fact.channels), fact.bits ? Tr.tr("%1 bit").arg(fact.bits) : "", Tr.tr("%1 Hz").arg(fact.rate)].filter(Boolean).join(", ");
    }

    function refresh(): void {
        helper.call(["state"], said => {
            if (!said.ok) {
                root.error = said.error;
                return;
            }
            root.devices = said.devices;
            root.off = said.off;
            root.streams = said.streams;
            root.events = said.events;
        }, null);
    }

    function act(args: var): void {
        root.error = "";
        helper.call(args, said => {
            root.error = said.ok ? "" : said.error;
            if (root.holders > 0)
                soon.restart();
        }, null);
    }

    function move(stream: string, device: string): void {
        root.act(["move", stream, device]);
    }

    function setBalance(id: string, value: real): void {
        root.devices = root.devices.map(d => d.id === id ? Object.assign({}, d, { balance: value }) : d);
        later.args = ["balance", id, value.toFixed(2)];
        later.restart();
    }

    function allow(card: string, kind: string, yes: bool): void {
        root.act(["allow", card, kind, yes ? "yes" : "no"]);
    }

    function setEvents(volume: real, muted: bool): void {
        root.events = { volume, muted };
        later.args = ["events", volume.toFixed(3), muted ? "yes" : "no"];
        later.restart();
    }

    function test(id: string): void {
        if (tester.busy)
            return;
        root.error = "";
        tester.call(["test", id], said => root.error = said.ok ? "" : said.error, null);
    }

    function reset(): void {
        root.act(["reset"]);
    }

    readonly property string seen: root.holders > 0 ? [...(root.audio?.sinks ?? []), ...(root.audio?.sources ?? []), ...(root.audio?.streams ?? [])].map(n => `${n.id}${n.isDefault ?? ""}`).join(" ") : ""

    onSeenChanged: {
        if (root.holders > 0)
            soon.restart();
    }

    HelperProcess {
        id: helper

        script: "sound.py"
    }

    // On its own: it takes as long as the sound
    HelperProcess {
        id: tester

        script: "sound.py"
    }

    Timer {
        id: soon

        interval: 300
        onTriggered: root.refresh()
    }

    // Only the last place of a slider that is being dragged
    Timer {
        id: later

        property var args: []

        interval: 80
        onTriggered: root.act(args)
    }
}
