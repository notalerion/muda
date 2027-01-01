// SPDX-License-Identifier: GPL-3.0-or-later
// New: the fingerprint of Pam.qml counts wrong tries, and a security key that is not plugged in is none
// Asks a security key for a touch beside the password, which it never holds up. pam_u2f says its cue only when a taught
// key is plugged in: https://developers.yubico.com/pam-u2f/Manuals/pam_u2f.8.html
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import qs.services

Scope {
    id: root

    required property bool secure
    property bool asks: false

    signal opened

    readonly property string user: String(Quickshell.env("USER") ?? "")
    property bool taught: false
    property bool untilPlugged: false
    readonly property bool wanted: root.secure && root.taught && !root.untilPlugged && !Films.away
    readonly property int shortestTouch: 2000

    onSecureChanged: {
        root.untilPlugged = false;
        if (root.secure)
            file.reload();
    }
    onWantedChanged: root.wanted ? talk.begin() : talk.end()

    FileView {
        id: file

        path: /^[a-z_][a-z0-9_-]{0,30}$/.test(root.user) ? `/etc/muda/security-keys/${root.user}` : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.taught = text().trim() !== ""
        onLoadFailed: root.taught = false
    }

    PamContext {
        id: talk

        property real cuedAt: 0

        function begin(): void {
            talk.cuedAt = 0;
            if (!talk.active && !talk.start())
                root.untilPlugged = true;
        }

        function end(): void {
            again.stop();
            talk.abort();
            root.asks = false;
        }

        config: "key"
        configDirectory: Quickshell.shellPath("assets/pam.d")
        onPamMessage: {
            if (responseRequired)
                return root.untilPlugged = true;
            talk.cuedAt = Date.now();
            root.asks = true;
        }
        onCompleted: result => {
            if (!root.wanted)
                return;
            if (result === PamResult.Success)
                return root.opened();
            if (talk.cuedAt > 0 && Date.now() - talk.cuedAt > root.shortestTouch)
                again.restart();
            else
                root.untilPlugged = true;
        }
    }

    Timer {
        id: again

        interval: 500
        onTriggered: root.untilPlugged ? root.untilPlugged = false : talk.begin()
    }

    Process {
        running: root.secure && root.taught
        command: ["setpriv", "--pdeathsig", "TERM", "udevadm", "monitor", "--udev", "--subsystem-match=hidraw"]
        stdout: SplitParser {
            onRead: line => {
                if (!/ (add|remove) /.test(line))
                    return;
                root.untilPlugged = true;
                again.restart();
            }
        }
    }
}
