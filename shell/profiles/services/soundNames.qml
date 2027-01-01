// SPDX-License-Identifier: GPL-3.0-or-later
// What each output and input is called in Muda: the user's own name, else the screen, the product or the socket, and the chip only to tell two apart.
// New: looked at the rename rules of WirePlumber (node.description in its config): they need a restart of the sound and change every program.
import QtQuick
import Quickshell
import Caelestia.I18n
import qs.services
import qs.utils
import "soundNames.js" as Names

Scope {
    id: root

    property var displays: []
    property var screens: []
    property bool watched: false

    property var all: []
    property bool looked: false
    readonly property var sockets: root.all.filter(s => s.chip !== "")

    readonly property var nodes: [...Audio.sinks, ...Audio.sources].filter(Boolean)
    readonly property string present: root.nodes.map(n => `${n.name} ${n.id}`).join("\n")

    readonly property var words: ({
            Speaker: Tr.tr("Speakers"),
            Line: Tr.tr("Speakers"),
            Analog: Tr.tr("Speakers"),
            Headphones: Tr.tr("Headphones"),
            Headset: Tr.tr("Headset"),
            SPDIF: Tr.tr("Digital output"),
            HDMI: "HDMI"
        })
    readonly property var inputWords: ({
            Mic: Tr.tr("Microphone"),
            Analog: Tr.tr("Microphone"),
            InternalMic: Tr.tr("Built-in microphone"),
            Headset: Tr.tr("Headset microphone"),
            Line: Tr.tr("Line input"),
            SPDIF: Tr.tr("Digital input")
        })

    readonly property var names: {
        const found = {};
        for (const node of root.nodes) {
            const socket = root.socketOf(node.name);
            if (socket)
                found[node.name] = root.nameOf(socket);
            else if (root.all.some(s => s.id === node.name))
                found[node.name] = root.described(node.name);
        }
        return found;
    }

    function socketOf(id: string): var {
        return root.sockets.find(s => s.id === id && s.now) ?? null;
    }

    function described(id: string): string {
        const node = root.nodes.find(n => n.name === id);
        return node?.description || id;
    }

    function screenName(shown: string): string {
        const same = root.displays.filter(s => s.model === shown);
        return (same.length === 1 ? root.screens.find(s => s.key === same[0].key)?.name : "") || shown;
    }

    function plain(socket: var): string {
        if (socket.screen !== "")
            return root.screenName(socket.screen);
        if (socket.product !== "")
            return socket.product;
        const word = (socket.kind === "out" ? root.words : root.inputWords)[socket.type];
        return word ?? root.described(socket.id);
    }

    function ownName(socket: var): string {
        return socket ? String(kept.values.names[Names.keyOf(root.sockets, socket)] ?? "") : "";
    }

    function nameOf(socket: var): string {
        return root.ownName(socket) || Names.automatic(root.sockets, socket, root.plain, root.described);
    }

    function nameOfSocket(id: string, port: string): string {
        const socket = root.sockets.find(s => s.id === id && s.port === port);
        if (!socket)
            return "";
        return socket.now || root.ownName(socket) ? root.nameOf(socket) : `${root.plain(socket)} (${socket.chip})`;
    }

    function pictureWord(id: string): string {
        return root.socketOf(id)?.product === "" ? root.socketOf(id).type : "";
    }

    function canRename(id: string): bool {
        return root.socketOf(id) !== null;
    }

    function isRenamed(id: string): bool {
        return root.ownName(root.socketOf(id)) !== "";
    }

    function takeNameBack(id: string): void {
        root.rename(id, "");
    }

    function rename(id: string, wished: string): void {
        const socket = root.socketOf(id);
        const name = wished.trim().slice(0, 60);
        if (!socket || name === root.names[id])
            return;
        kept.change({ names: Object.assign({}, kept.values.names, { [Names.keyOf(root.sockets, socket)]: name || undefined }) });
    }

    function isPlugged(id: string): var {
        return root.all.find(s => s.id === id && s.now)?.plugged ?? null;
    }

    function look(): void {
        helper.call(["sockets"], said => {
            if (said.ok)
                root.all = said.sockets;
            else
                console.warn(`[sound] ${said.error}`);
            root.looked = true;
        }, null);
    }

    onPresentChanged: Qt.callLater(root.look)
    onWatchedChanged: {
        SoundEvents.listen("names", root.watched);
        if (root.watched)
            root.look();
    }

    Connections {
        target: root.watched ? SoundEvents : null

        function onBegan(): void {
            root.look();
        }

        function onHappened(line: string): void {
            if (line.includes("'change' on card "))
                afterTheDrag.restart();
        }
    }

    Timer {
        id: afterTheDrag

        interval: 250
        onTriggered: root.look()
    }

    Binding {
        target: Audio
        property: "names"
        value: root.names
    }

    Kept {
        id: kept

        name: "sound-names"
        standards: ({ names: {} })
    }

    HelperProcess {
        id: helper

        script: "sound.py"
    }
}
