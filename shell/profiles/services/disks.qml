// SPDX-License-Identifier: GPL-3.0-or-later
// Disks and partitions (modules/disk-management/disks.py). Follows changes only while a page holds it, but always hears a disk
// that begins to fail: UDisks2 looks every ten minutes, wakes no sleeping disk for it, and signals only what changed.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import Caelestia.Services
import qs.modules.nexus
import qs.pieces
import qs.utils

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
    readonly property int mostTold: 50
    readonly property var healthWords: ({
            good: Tr.tr("Healthy"),
            failing: Tr.tr("Is failing"),
            readonly: Tr.tr("Can only be read now"),
            spare: Tr.tr("Nearly worn out"),
            hot: Tr.tr("Too hot or too cold"),
            warns: Tr.tr("Reports a fault")
        })
    readonly property var alarms: ({
            failing: Tr.tr("A disk is failing"),
            readonly: Tr.tr("A disk can only be read now"),
            spare: Tr.tr("A disk is nearly worn out")
        })
    readonly property var lasting: root.disks.filter(d => d.kind !== "cd")

    function called(disk: var): string {
        return disk.name || disk.device;
    }

    function healthOf(disk: var): string {
        return root.healthWords[disk.health] ?? Tr.tr("Does not say");
    }

    function tellFaults(): void {
        const before = kept.values.told;
        const told = [...before];
        for (const disk of root.disks.filter(d => d.fault)) {
            const key = `${disk.drive || root.called(disk)} ${disk.health}`;
            if (told.includes(key))
                continue;
            told.push(key);
            notices.tell(root.alarms[disk.health], Tr.tr("%1 (%2). Copy your files to another disk before you do anything else.").arg(root.called(disk)).arg(Size.words(disk.size)), "drive-harddisk", {
                options: ["-u", "critical"],
                buttons: [["default", Tr.tr("Open Backup")]],
                pressed: () => WindowFactory.openPage("backup")
            });
        }
        if (told.length > before.length)
            kept.change({ told: told.slice(-root.mostTold) });
    }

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
            root.tellFaults();
        }, null);
    }

    function act(args: var): void {
        root.error = "";
        helper.call(args, said => {
            root.error = said.ok ? "" : said.error;
            root.load();
        }, null);
    }

    function mount(key: string): void {
        root.act(["mount", key]);
    }

    function unmount(key: string): void {
        root.act(["unmount", key]);
    }

    function label(key: string, name: string): void {
        root.act(["label", key, name]);
    }

    // Its own window asks and does it: modules/disk-management/format.qml
    function format(what: string): void {
        Quickshell.execDetached([`${Paths.modules}/disk-management/open-format`, what]);
    }

    function start(key: string, on: bool): void {
        root.act(["start", key, on ? "yes" : "no"]);
    }

    HelperProcess {
        id: helper

        script: `file://${Paths.modules}/disk-management/disks.py`
    }

    Kept {
        id: kept

        name: "disk-health"
        standards: ({ told: [] })
        onRead: root.load()
    }

    Notices {
        id: notices

        app: Tr.tr("Disks")
    }

    BusWatch {
        service: "org.freedesktop.UDisks2"
        matches: ["Drive.Ata", "NVMe.Controller"].map(part => `org.freedesktop.DBus.Properties PropertiesChanged org.freedesktop.UDisks2.${part}`)
        onReceived: (member, names) => {
            if (names.some(n => ["SmartFailing", "SmartCriticalWarning"].includes(n)))
                root.load();
        }
    }

    BusWatch {
        enabled: root.holders > 0
        service: "org.freedesktop.UDisks2"
        matches: ["org.freedesktop.DBus.ObjectManager InterfacesAdded", "org.freedesktop.DBus.ObjectManager InterfacesRemoved", ...["Filesystem", "Encrypted", "Block"].map(part => `org.freedesktop.DBus.Properties PropertiesChanged org.freedesktop.UDisks2.${part}`)]
        onReceived: (member, names) => {
            if (member !== "PropertiesChanged" || names.some(n => ["MountPoints", "CleartextDevice", "IdLabel", "Configuration"].includes(n)))
                root.load();
        }
    }
}
