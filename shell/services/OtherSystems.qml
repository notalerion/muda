// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at logind's SetRebootToBootLoaderEntry, which only systemd-boot answers; modules/devices/system/next-start does the work
pragma Singleton

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.profiles.services

Singleton {
    id: root

    readonly property string program: "/usr/local/lib/muda/next-start"
    // [{ id, name }], empty where this computer has one system only
    property var list: []
    // Where the next start goes, "" is the usual one
    property string next: ""

    function nameOf(id: string): string {
        return root.list.find(s => s.id === id)?.name ?? "";
    }

    // Asked before any window is closed: done() only when that system can still be started
    function check(id: string, done: var): void {
        asRoot.call([root.program, "check", id], said => said.ok ? done() : root.tellGone(id));
    }

    function settle(id: string, done: var): void {
        if (id === root.next) {
            done(true);
            return;
        }
        const before = root.next;
        asRoot.call(id === "" ? [root.program, "usual", before] : [root.program, "once", id], said => {
            if (said.ok)
                root.next = id;
            else if (id !== "")
                asRoot.call([root.program, "usual", id], () => {});
            done(said.ok === true);
        });
    }

    function tellGone(id: string): void {
        notices.tell(Tr.tr("%1 cannot be started from here").arg(root.nameOf(id)), Tr.tr("The computer stays on. Nothing was changed."), "dialog-warning");
    }

    HelperProcess {
        id: asRoot

        script: "pkexec"
        repeats: true
        limit: 15
    }

    HelperProcess {
        id: finder

        script: "sh"
        limit: 10
        Component.onCompleted: finder.call(["-c", 'test -x "$1" && exec "$1" list || printf "{\\"ok\\":true,\\"systems\\":[]}\\n"', "--", root.program], said => root.list = said.systems ?? [])
    }

    Notices {
        id: notices

        app: Tr.tr("Power")
    }
}
