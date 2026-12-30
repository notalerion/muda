// SPDX-License-Identifier: GPL-3.0-or-later
// Disks and partitions for pages (modules/disk-management/disks.py). Follows changes only while a page holds it.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    // As disks.py describes them
    property var disks: []
    property bool ready: false
    // The module or UDisks2 is not there
    property bool missing: false
    property string error: ""
    readonly property bool busy: ["mount", "unmount", "label", "start"].includes(helper.running)
    property int holders: 0

    function hold(on: bool): void {
        root.holders = Math.max(0, root.holders + (on ? 1 : -1));
        if (on)
            root.load();
    }

    function load(): void {
        helper.call(["state"], said => {
            root.missing = !said.ok;
            root.disks = said.disks ?? [];
            root.ready = true;
        }, null);
    }

    function act(args: var): void {
        root.error = "";
        helper.call(args, said => {
            root.error = said.ok ? "" : said.error;
            root.load();
        }, null);
    }

    function mount(device: string): void {
        root.act(["mount", device]);
    }

    function unmount(device: string): void {
        root.act(["unmount", device]);
    }

    function label(device: string, name: string): void {
        root.act(["label", device, name]);
    }

    function start(device: string, on: bool): void {
        root.act(["start", device, on ? "yes" : "no"]);
    }

    HelperProcess {
        id: helper

        script: `file://${String(Quickshell.env("MUDA_MODULES_ROOT") || "") || Quickshell.shellPath("../modules")}/disk-management/disks.py`
    }

    Process {
        running: root.holders > 0
        command: [
            "dbus-monitor", "--system",
            "type='signal',sender='org.freedesktop.UDisks2',interface='org.freedesktop.DBus.ObjectManager'",
            "type='signal',sender='org.freedesktop.UDisks2',interface='org.freedesktop.DBus.Properties',arg0='org.freedesktop.UDisks2.Filesystem'",
            "type='signal',sender='org.freedesktop.UDisks2',interface='org.freedesktop.DBus.Properties',arg0='org.freedesktop.UDisks2.Encrypted'",
            "type='signal',sender='org.freedesktop.UDisks2',interface='org.freedesktop.DBus.Properties',arg0='org.freedesktop.UDisks2.Block'",
            "type='signal',sender='org.freedesktop.DBus',interface='org.freedesktop.DBus',member='NameOwnerChanged',arg0='org.freedesktop.UDisks2'"
        ]
        stdout: SplitParser {
            onRead: line => {
                if (/InterfacesAdded|InterfacesRemoved|MountPoints|CleartextDevice|IdLabel|Configuration|NameOwnerChanged/.test(line))
                    soon.restart();
            }
        }
    }

    Timer {
        id: soon

        interval: 300
        onTriggered: root.load()
    }
}
