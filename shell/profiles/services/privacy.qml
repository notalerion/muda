// SPDX-License-Identifier: GPL-3.0-or-later
// Opened files, camera, microphone and screen, saved passwords, for the settings pages: read when a page asks.
// Which program recorded last is written down when PipeWire tells of a new recording (events, no polling).
// A saved password is read only after the user's own, is kept here for 15 seconds and nowhere else.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Services.Pipewire

Scope {
    id: root

    property var tr: text => text
    // The folder with the PAM file "passwd"; without it no password can be checked and none is shown
    property string pamDir: ""

    // { on, days, count }
    property var recent: ({ on: true, days: -1, count: 0 })
    // { portal, off: { camera, microphone }, camera, microphone, screen }
    property var access: ({ portal: true, off: {}, camera: [], microphone: [], screen: [] })
    // "camera", "microphone" or "screen": whose page is open
    property string opened: "camera"
    // [{ kind, app, binary }] now, and { kind: { app: { binary, last } } } before
    property var using: []
    property var history: ({})

    // null: not read. [{ id, label, user, where, changed }]
    property var secrets: null
    property bool locked: false
    property bool noKeyring: false
    // The one that can be read now
    property string shownId: ""
    property string shownText: ""
    readonly property bool checking: pam.active || reader.running
    readonly property bool busy: helper.busy
    property string error: ""

    // ---- Opened files ----

    function takeRecent(said: var): void {
        root.error = said.ok ? "" : said.error;
        if (said.ok)
            root.recent = said;
    }

    function loadRecent(): void {
        helper.call(["recent"], root.takeRecent, null);
    }

    function setRecent(on: bool): void {
        helper.call(["recent-on", on ? "on" : "off"], root.takeRecent, null);
    }

    function setRecentDays(days: int): void {
        helper.call(["recent-days", String(days)], root.takeRecent, null);
    }

    function clearRecent(): void {
        helper.call(["recent-clear"], root.takeRecent, null);
    }

    // ---- Camera, microphone, screen ----

    function takeAccess(said: var): void {
        root.error = said.ok ? "" : said.error;
        if (said.ok)
            root.access = said;
    }

    function loadAccess(): void {
        helper.call(["access"], root.takeAccess, null);
        root.look();
    }

    function setOff(kind: string, off: bool): void {
        helper.call(["off", kind, off ? "on" : "off"], root.takeAccess, null);
    }

    function setAllowed(kind: string, app: string, on: bool): void {
        helper.call(["allow", kind, app, on ? "on" : "off"], root.takeAccess, null);
    }

    function forgetScreen(app: string): void {
        helper.call(["forget-screen", app], root.takeAccess, null);
    }

    // Programs of one kind, the newest first: [{ app, binary, now, last }]
    function users(kind: string): var {
        const now = root.using.filter(u => u.kind === kind);
        const old = root.history[kind] ?? {};
        return [...now.map(u => ({ app: u.app, binary: u.binary, now: true, last: Date.now() })), ...Object.keys(old).filter(a => !now.some(u => u.app === a)).map(a => ({ app: a, binary: old[a].binary, now: false, last: old[a].last })).sort((a, b) => b.last - a.last)];
    }

    function look(): void {
        helper.call(["using"], said => {
            if (!said.ok)
                return;
            root.using = said.now;
            if (said.now.length === 0)
                return;
            const all = Object.assign({}, root.history);
            for (const u of said.now)
                all[u.kind] = Object.assign({}, all[u.kind], { [u.app]: { binary: u.binary, last: Date.now() } });
            root.history = all;
            log.setText(JSON.stringify(all));
        }, null);
    }

    function clearHistory(): void {
        root.history = {};
        log.setText("{}");
    }

    readonly property int recordings: Pipewire.nodes.values.filter(n => n.isStream && n.type !== PwNodeType.AudioOutStream).length

    onRecordingsChanged: soon.restart()

    // The connections of a new recording come a moment after it
    Timer {
        id: soon

        interval: 1500
        onTriggered: root.look()
    }

    // ---- Saved passwords ----

    function takeSecrets(said: var): void {
        root.noKeyring = !said.ok && said.error === "missing";
        root.error = said.ok || root.noKeyring ? "" : said.error;
        if (said.ok) {
            root.secrets = said.items;
            root.locked = said.locked;
        }
    }

    function loadSecrets(): void {
        helper.call(["secrets"], root.takeSecrets, null);
    }

    function unlock(): void {
        helper.call(["unlock"], root.takeSecrets, null);
    }

    function removeSecret(id: string): void {
        root.hide();
        helper.call(["secret-remove", id], root.takeSecrets, null);
    }

    function hide(): void {
        hiding.stop();
        root.shownId = "";
        root.shownText = "";
    }

    // The user's password first, then the secret for 15 seconds
    function reveal(id: string, password: string): void {
        if (root.checking)
            return;
        root.hide();
        if (root.pamDir === "") {
            root.error = root.tr("Your password cannot be checked here.");
            return;
        }
        root.error = "";
        pam.wanted = id;
        pam.buffer = password;
        if (!pam.start())
            pam.buffer = "";
    }

    PamContext {
        id: pam

        property string wanted: ""
        property string buffer: ""

        config: "passwd"
        configDirectory: root.pamDir

        onResponseRequiredChanged: {
            if (!responseRequired)
                return;
            respond(buffer);
            buffer = "";
        }
        onCompleted: result => {
            buffer = "";
            if (result === PamResult.Success) {
                reader.command = ["python3", Qt.resolvedUrl("privacy.py").toString().replace(/^file:\/\//, ""), "secret", wanted];
                reader.running = true;
            } else {
                root.error = result === PamResult.MaxTries ? root.tr("Too many wrong passwords. Wait a while.") : root.tr("The password is incorrect.");
            }
        }
    }

    // Not through the helper: that one keeps the last answer
    Process {
        id: reader

        stdout: SplitParser {
            onRead: text => {
                const said = JSON.parse(text);
                if (!said.ok) {
                    root.error = ({
                            missing: root.tr("No program that keeps passwords is running."),
                            locked: root.tr("The keyring is still locked."),
                            binary: root.tr("This entry holds data, not a text.")
                        })[said.error] ?? said.error;
                    return;
                }
                root.shownText = said.secret;
                root.shownId = pam.wanted;
                hiding.restart();
            }
        }
    }

    Timer {
        id: hiding

        interval: 15000
        onTriggered: root.hide()
    }

    HelperProcess {
        id: helper

        script: "privacy.py"
    }

    FileView {
        id: log

        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/recordings.json`
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                root.history = JSON.parse(text());
            } catch (e) {}
        }
    }
}
