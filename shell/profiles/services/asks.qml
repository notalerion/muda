// SPDX-License-Identifier: GPL-3.0-or-later
// Questions of programs outside: which program opens a file, whether one may use the camera.
// New: looked at shell/profiles/PolkitHost.qml and Quickshell's IpcHandler, which cannot answer later.
// Who asks: plugins/file-dialog/portal.cpp, one connection for each question, one line for each word.
//   in   { kind: "open", app, last, type, file, scheme, path, link }, path and link only from desktop_files.py, open-or-ask and open-link-or-ask; or { kind: "allow", app, title, reason, note }; { kind: "changed" }
//   out  shown; then once: yes [ID], always ID, no. A connection that ends without an answer: gtk is asked
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Models
import qs.pieces
import qs.services

Scope {
    id: root

    required property AppsService apps
    readonly property int most: 8
    property var waiting: []
    readonly property var current: root.waiting[0] ?? null
    property bool inSight: false
    // A click or key meant for something else, or the second half of a double click, answers nothing
    property bool listening: false

    onCurrentChanged: {
        settling.stop();
        root.listening = false;
    }

    Timer {
        id: settling

        interval: 1000
        onTriggered: root.listening = root.current !== null
    }

    function plain(text: var, most: int): string {
        const line = String(text ?? "").replace(/[\u0000-\u0020\u007f-\u00a0\u200b-\u200f\u2028-\u202e\u2060-\u2069\ufeff]+/g, " ").trim();
        return line.length > most ? `${line.slice(0, most)}…` : line;
    }

    // Only the exact entry: a program with a similar name must not get the face of another
    function programOf(id: string): var {
        const entry = id === "" ? null : ProgramFiles.byId(id);
        return {
            id: root.plain(id, 80),
            name: root.plain(entry?.name ?? id, 60),
            icon: entry ? root.apps.iconFor(id) : root.apps.genericIcon
        };
    }

    function hear(link: var, line: string): void {
        const said = Json.read(line, null, "asks");
        if (link.asked && said?.kind === "changed")
            return root.list(link);
        if (link.asked || !["open", "allow"].includes(said?.kind) || root.waiting.length >= root.most) {
            link.connected = false;
            return;
        }
        link.asked = {
            kind: said.kind,
            program: root.programOf(String(said.app ?? "")),
            title: root.plain(said.title, 120),
            reason: root.plain(said.reason, 300),
            note: root.plain(said.note, 300),
            type: String(said.type ?? ""),
            last: said.last ? `${said.last}.desktop` : "",
            file: root.plain(said.file, 80),
            path: String(said.path ?? ""),
            link: String(said.link ?? ""),
            scheme: root.plain(said.scheme, 30)
        };
        link.screenName = Hypr.focusedMonitor?.name ?? "";
        root.waiting = [...root.waiting, link];
        if (root.inSight)
            link.say("shown");
        if (said.kind === "open")
            root.list(link);
    }

    function list(link: var): void {
        if (link.asked.kind !== "open")
            return;
        helper.call(["open-with-type", link.asked.type], said => {
            link.suggested = said.apps ?? [];
            link.others = said.others ?? [];
            link.listed = true;
        }, null);
    }

    // Later: a word to someone who has hung up ends the question, and that while its window is still being made
    function shown(): void {
        Qt.callLater(root.tellShown);
    }

    function tellShown(): void {
        root.inSight = root.waiting.length > 0;
        if (!root.listening)
            settling.restart();
        root.waiting.forEach(link => link.say("shown"));
    }

    function forget(link: var): void {
        root.waiting = root.waiting.filter(l => l !== link);
        if (root.waiting.length === 0)
            root.inSight = false;
    }

    function answer(link: var, word: string): void {
        if (!root.waiting.includes(link))
            return;
        link.say(word);
        link.connected = false;
        root.forget(link);
    }

    function takes(link: var): bool {
        return root.listening && link === root.current;
    }

    function refuse(link: var): void {
        root.answer(link, "no");
    }

    function allow(link: var, yes: bool): void {
        if (root.takes(link))
            root.answer(link, yes ? "yes" : "no");
    }

    function open(link: var, app: string, always: bool): void {
        if (!root.takes(link))
            return;
        const id = app.replace(/\.desktop$/, "");
        if (!always)
            return root.answer(link, `yes ${id}`);
        helper.call(["open-always", link.asked.type, app], () => root.answer(link, `always ${id}`), null);
    }

    component Link: Socket {
        id: link

        property var asked: null
        property string screenName: ""
        property var suggested: []
        property var others: []
        property bool listed: false

        function say(word: string): void {
            link.write(`${word}\n`);
            link.flush();
        }

        parser: SplitParser {
            onRead: line => root.hear(link, line)
        }
        onConnectionStateChanged: {
            if (!link.connected)
                root.forget(link);
        }
    }

    SocketServer {
        active: true
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/muda-asks.sock`
        handler: Component {
            Link {}
        }
    }

    HelperProcess {
        id: helper

        script: "desktop_files.py"
        repeats: true
    }
}
