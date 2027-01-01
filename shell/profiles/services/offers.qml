// SPDX-License-Identifier: GPL-3.0-or-later
// Programs of the Store for a kind of file or link that nothing here opens. Only the kind is asked for, never the file or link.
// New: looked at modules/store/open and MoveInFile.qml, which lead to the Store but do not come back to the file
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Models
import qs.utils

Scope {
    id: root

    readonly property int patience: 3600000
    // apps: [{ key, name, summary, icon, size }] for this type
    property string type: ""
    property var apps: []
    // Mail that is read in the browser: [{ id, name, site }]
    property var mails: []
    // The file or link that waits for its program: { command, target, until }
    property var waiting: null

    function look(type: string): void {
        if (root.type === type && root.apps.length > 0)
            return;
        root.type = type;
        root.apps = [];
        if (type === "" || type === "application/octet-stream")
            return;
        store.call(["opens", type, Qt.locale().name], said => {
            if (root.type === type)
                root.apps = said.apps ?? [];
        }, null);
    }

    function lookMails(): void {
        if (root.mails.length === 0)
            opener.call(["web-mails"], said => root.mails = said.mails ?? [], null);
    }

    function chooseMail(id: string, link: string): void {
        opener.call(["choose-web-mail", id, link], null, null);
    }

    // path, link: opened as soon as a program for it is there, "" when it is not known
    function take(key: string, path: string, link: string): void {
        const target = path || link;
        root.waiting = target !== "" ? { command: path !== "" ? "open-fitting" : "open-fitting-link", target, until: Date.now() + root.patience } : null;
        Quickshell.execDetached([`${Paths.modules}/store/open`, key]);
    }

    function openWaiting(): void {
        const wanted = root.waiting;
        if (!wanted)
            return;
        if (Date.now() > wanted.until) {
            root.waiting = null;
            return;
        }
        opener.call([wanted.command, wanted.target], said => {
            if (root.waiting === wanted && (said.opened || !said.ok))
                root.waiting = null;
        }, null);
    }

    Connections {
        target: root.waiting ? ProgramFiles : null

        function onRevisionChanged(): void {
            root.openWaiting();
        }
    }

    HelperProcess {
        id: store

        script: `${Paths.modules}/../build/plugins/muda-store`
        latest: true
    }

    HelperProcess {
        id: opener

        script: "desktop_files.py"
        repeats: true
    }
}
