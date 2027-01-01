// SPDX-License-Identifier: GPL-3.0-or-later
// Sound beyond volume (sound.py): where each program plays, balance, test, devices that are not allowed.
// Reads only while a page holds it.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.utils
import Caelestia.I18n

Scope {
    id: root

    property var devices: []
    property var off: []
    property var streams: []
    // Volume of system sounds: { volume, muted }, null when unknown
    property var events: null
    property string error: ""
    readonly property string notRunning: Tr.tr("The sound service does not run")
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

    function errorOf(said: var): string {
        return said.ok ? "" : said.error === "not-running" ? root.notRunning : said.error;
    }

    function refresh(): void {
        helper.call(["state"], said => {
            if (!said.ok) {
                root.error = root.errorOf(said);
                return;
            }
            if (root.error === root.notRunning)
                root.error = "";
            root.devices = said.devices;
            root.off = said.off;
            root.streams = said.streams;
            root.events = said.events;
        }, null);
    }

    function act(args: var): void {
        root.error = "";
        helper.call(args, said => {
            root.error = root.errorOf(said);
            if (root.holders > 0)
                root.refresh();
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

    readonly property int latest: 500
    readonly property string lateHint: Tr.tr("Players and browsers hold the picture back by as much. Games cannot")

    function late(id: string): int {
        const fact = root.device(id);
        return fact?.keepsLate ? fact.late : kept.values.late[id] ?? 0;
    }

    function lateText(ms: int): string {
        return ms === 0 ? Tr.tr("Usual") : Tr.tr("%1 ms").arg(ms);
    }

    function setLate(id: string, wished: real): void {
        const ms = Math.round(wished / 10) * 10;
        const fact = root.device(id);
        if (!fact || ms === root.late(id))
            return;
        if (fact.keepsLate)
            root.devices = root.devices.map(d => d.id === id ? Object.assign({}, d, { late: ms }) : d);
        else
            kept.change({ late: Object.assign({}, kept.values.late, { [id]: ms > 0 ? ms : undefined }) });
        later.args = ["late", id, String(ms)];
        later.restart();
    }

    Kept {
        id: kept

        name: "late-outputs"
        folder: Paths.state
        standards: ({ late: {} })
    }

    Variants {
        model: (root.audio?.sinks ?? []).filter(d => kept.values.late[d.id] > 0)

        QtObject {
            id: returned

            required property var modelData
            readonly property bool ready: Boolean(returned.modelData?.modelData?.ready)

            onReadyChanged: returned.giveBack()
            Component.onCompleted: returned.giveBack()

            function giveBack(): void {
                const ms = kept.values.late[returned.modelData?.id];
                if (returned.ready && ms)
                    helper.call(["late", returned.modelData.id, String(ms)], said => {
                        if (!said.ok)
                            console.warn(`[sound] ${said.error}`);
                    }, null);
            }
        }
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
        tester.call(["test", id], said => root.error = root.errorOf(said), null);
    }

    function reset(): void {
        root.act(["reset"]);
    }

    readonly property string seen: root.holders > 0 ? [...(root.audio?.sinks ?? []), ...(root.audio?.sources ?? []), ...(root.audio?.streams ?? [])].map(n => `${n.id}${n.isDefault ?? ""}`).join(" ") : ""

    onSeenChanged: {
        if (root.holders > 0)
            root.refresh();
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

    // Only the last place of a slider that is being dragged
    Timer {
        id: later

        property var args: []

        interval: 80
        onTriggered: root.act(args)
    }
}
