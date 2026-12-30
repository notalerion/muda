// SPDX-License-Identifier: GPL-3.0-or-later
// Disks and partitions for pages (modules/disk-management/disks.py). Follows changes only while a page holds it.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Services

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

    BusWatch {
        enabled: root.holders > 0
        service: "org.freedesktop.UDisks2"
        matches: ["org.freedesktop.DBus.ObjectManager InterfacesAdded", "org.freedesktop.DBus.ObjectManager InterfacesRemoved", ...["Filesystem", "Encrypted", "Block"].map(part => `org.freedesktop.DBus.Properties PropertiesChanged org.freedesktop.UDisks2.${part}`)]
        onReceived: (member, names) => {
            if (member !== "PropertiesChanged" || names.some(n => ["MountPoints", "CleartextDevice", "IdLabel", "Configuration"].includes(n)))
                soon.restart();
        }
    }

    Timer {
        id: soon

        interval: 300
        onTriggered: root.load()
    }
}
