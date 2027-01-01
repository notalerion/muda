// SPDX-License-Identifier: GPL-3.0-or-later
// What plays stops after a time or at the end of the piece: softer for ten seconds, paused, and the volume as before.
// New: looked at Later.qml (switches the whole computer off) and the MPRIS specification, which knows no such time:
// https://specifications.freedesktop.org/mpris-spec/latest/
pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Caelestia.I18n
import Caelestia.Services
import qs.services
import qs.utils
import "../pieces/appNames.js" as Names

Singleton {
    id: root

    // { at: ms since 1970 } or { piece: the player on the bus }; {} is off
    readonly property var wish: {
        const w = kept.stored ?? {};
        return w.session === root.sessionName && (w.at > 0 || w.piece) ? w : ({});
    }
    readonly property string sessionName: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ?? ""
    readonly property bool on: root.wish.session !== undefined
    readonly property MprisPlayer player: root.wish.piece ? Players.list.find(p => p.dbusName === root.wish.piece) ?? null : null
    readonly property var heard: Players.heardHere.filter(p => p.canPause)
    readonly property bool offered: root.on || root.heard.length > 0

    // "starting", "", "softer" in the last seconds, "ending" until the players are silent
    property string state: "starting"
    property int minutes: -1
    readonly property string left: root.on ? Power.shortTime(root.minutes) : ""
    readonly property string status: root.left ? Tr.tr("Stops in %1").arg(root.left) : root.on ? Tr.tr("Stops soon") : Tr.tr("Stop after")

    readonly property int softFor: 10000
    // Before the next piece of a list begins
    readonly property int beforeEnd: 500
    // Longest gap between two pieces that is not yet "somebody paused it"
    readonly property int longestGap: 20000

    // The streams that were made softer, with the volume to give back: [{ id, app, volume }]. WirePlumber keeps the
    // last volume of a program, so one that is gone gets its own back when it comes again
    readonly property var softened: Array.isArray(volumes.stored?.streams) ? volumes.stored.streams : []

    function choices(): var {
        const time = minutes => ({ text: minutes === 60 ? Tr.tr("1 hour") : Tr.tr("%1 minutes").arg(minutes), brief: `${minutes}m`, value: String(minutes) });
        const piece = root.pieceLeft(Players.active) > 0 && root.heard.includes(Players.active);
        return [...[15, 30, 60].map(time), ...(piece ? [{ text: Tr.tr("At the end of this piece"), brief: Tr.trCtx("end", "stop what plays at the end of the piece"), value: "piece" }] : [])];
    }

    function choose(value: string): void {
        const minutes = Number(value);
        const when = value === "piece" ? { piece: Players.active?.dbusName } : { at: Date.now() + minutes * 60000 };
        if (when.piece || minutes > 0)
            kept.put(Object.assign({ session: root.sessionName }, when));
    }

    function cancel(): void {
        next.stop();
        if (root.state !== "starting")
            root.state = "";
        root.minutes = -1;
        if (root.on)
            kept.put({});
    }

    // Milliseconds; NaN when the player does not say
    function pieceLeft(p: MprisPlayer): real {
        const timed = p?.lengthSupported && p.positionSupported && p.length > 0 && p.length < 2147483647;
        return timed ? (p.length - p.position) / (p.rate || 1) * 1000 : NaN;
    }

    function leftNow(): real {
        return root.wish.piece ? root.pieceLeft(root.player) - root.beforeEnd : root.wish.at - Date.now();
    }

    function look(): void {
        next.stop();
        if (root.wish.session === undefined || ["starting", "ending"].includes(root.state))
            return;
        const left = root.leftNow();
        if (isNaN(left)) {
            root.minutes = -1;
            return;
        }
        root.minutes = Math.max(1, Math.ceil(left / 60000));
        if (left <= 0) {
            root.finish();
        } else if (left <= root.softFor) {
            root.state = "softer";
            root.soften(left / root.softFor);
        } else {
            root.state = "";
            next.wait(left, root.softFor);
        }
    }

    function finish(): void {
        next.stop();
        root.state = "ending";
        Players.hush();
        root.minutes = -1;
        kept.put({});
    }

    function appOf(stream: PwNode): string {
        return stream.properties["application.name"] || stream.name;
    }

    function spelled(names: var): var {
        return [].concat(...names.map(n => Names.spellings(n)));
    }

    function belongs(stream: PwNode, p: MprisPlayer): bool {
        const names = root.spelled([p.desktopEntry, p.identity]);
        const facts = stream.properties;
        return root.spelled([facts["application.name"], facts["application.process.binary"], facts["application.id"]]).some(n => names.includes(n));
    }

    function openStreams(): var {
        return Audio.streams.filter(s => s?.ready && s.audio && s.type === PwNodeType.AudioOutStream);
    }

    function entryOf(stream: PwNode): var {
        const same = root.softened.filter(e => e.app === root.appOf(stream));
        return same.find(e => e.id === stream.id) ?? same.find(e => !Audio.streams.some(s => s?.id === e.id)) ?? null;
    }

    function soften(part: real): void {
        const own = root.openStreams().filter(s => root.heard.some(p => root.belongs(s, p)));
        const entries = own.map(s => root.entryOf(s) ?? { id: s.id, app: root.appOf(s), volume: s.audio.volume });
        const fresh = entries.filter(e => !root.softened.includes(e));
        if (fresh.length > 0)
            volumes.put({ streams: [...root.softened, ...fresh].slice(-20) });
        own.forEach((s, i) => Audio.setLevel(s, entries[i].volume * part));
    }

    function giveBack(): void {
        if (root.state !== "")
            return;
        const pairs = root.openStreams().map(s => ({ stream: s, entry: root.entryOf(s) })).filter(p => p.entry);
        if (pairs.length === 0)
            return;
        pairs.forEach(p => Audio.setLevel(p.stream, p.entry.volume));
        volumes.put({ streams: root.softened.filter(e => !pairs.some(p => p.entry === e)) });
    }

    onWishChanged: root.look()
    onPlayerChanged: root.look()

    Kept {
        id: kept

        name: "stop-after"
        folder: `${Quickshell.env("XDG_RUNTIME_DIR")}/muda`
    }

    Kept {
        id: volumes

        name: "softened"
    }

    MinuteTimer {
        id: next

        onTriggered: root.look()
    }

    Timer {
        interval: ({ starting: 3000, softer: 200, ending: 1000 })[root.state] ?? 0
        repeat: root.state === "softer"
        running: root.state !== ""
        onTriggered: {
            if (root.state !== "softer")
                root.state = "";
            root.look();
        }
    }

    Timer {
        interval: root.state === "softer" ? 2000 : root.longestGap
        running: root.on && root.state !== "starting" && root.heard.length === 0
        onTriggered: root.cancel()
    }

    Instantiator {
        model: root.softened.length > 0 && root.state === "" ? Audio.streams : []

        QtObject {
            required property PwNode modelData
            readonly property bool ready: Boolean(modelData?.ready && modelData.audio)

            onReadyChanged: Qt.callLater(root.giveBack)
            Component.onCompleted: Qt.callLater(root.giveBack)
        }
    }

    Connections {
        function onPositionChanged(): void {
            if (root.state === "")
                root.look();
        }

        function onPostTrackChanged(): void {
            if (root.state === "softer")
                root.finish();
            else
                root.look();
        }

        target: root.player
    }

    Connections {
        function onAboutToSleep(): void {
            root.cancel();
        }

        function onClockChanged(): void {
            if (next.running && root.wish.at)
                kept.put(Object.assign({}, root.wish, { at: next.endNow() }));
        }

        target: SessionManager
    }
}
