// SPDX-License-Identifier: GPL-3.0-or-later
// Drives that are plugged in and taken out (UDisks2, events only), and the list for the device page.
// A new drive is told, nothing is mounted before somebody asks; not while the screen is locked: then it waits.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Services
import Caelestia.I18n
import qs.utils

Scope {
    id: root

    readonly property bool locked: SessionManager.locked

    // [{ id, name, usb, volumes: [{ device, label, fs, size, mount, locked }] }]
    property var drives: []
    property bool available: false
    property string error: ""
    // The drive that is being taken out
    property string ejecting: ""

    // The encrypted drive whose password is asked for: { device, name }
    property var asked: null
    property bool unlocking: false
    property string refused: ""

    // What a new drive does: "ask", "open" or "nothing"
    readonly property string autoPlay: ["open", "nothing"].includes(kept.values.autoPlay) ? kept.values.autoPlay : "ask"
    readonly property bool onDesktop: kept.values.onDesktop === true
    // The icon "This PC" on the desktop
    readonly property bool pcOnDesktop: kept.values.pcOnDesktop !== false

    // { computer, groups }: read when a page asks
    property var tree: ({ computer: "", groups: [] })

    // Something was plugged in or taken out, also while the screen is locked
    signal changed(added: bool)

    property bool started: false
    property var there: []
    // Drives that were seen
    property var known: []

    function title(volume: var, drive: var): string {
        return volume.label || drive?.name || Tr.tr("USB Drive");
    }

    function size(volume: var): string {
        return Qt.locale().formattedDataSize(volume.size, 0, Locale.DataSizeSIFormat);
    }

    // A stick that starts computers has small volumes beside the one with the files
    function largest(drive: var): var {
        return drive.volumes.reduce((a, b) => b.size > a.size ? b : a);
    }

    function programs(holders: var): string {
        return holders.map(h => DesktopEntries.heuristicLookup(h.name)?.name || h.name).filter((n, i, all) => all.indexOf(n) === i).slice(0, 3).join(", ");
    }

    function find(device: string): var {
        for (const d of root.drives) {
            const v = d.volumes.find(v => v.device === device);
            if (v)
                return { drive: d, volume: v };
        }
        return null;
    }

    function refresh(): void {
        helper.call(["devices", "drives"], said => {
            root.available = said.ok;
            if (!said.ok)
                return;
            root.drives = said.drives;
            root.arrivals();
        }, null);
    }

    function arrivals(): void {
        const now = root.drives.map(d => d.id);
        if (root.asked && !root.unlocking && !root.find(root.asked.device)?.volume.locked)
            root.asked = null;
        // What was there at login is not new
        if (!root.started) {
            root.started = true;
            root.known = now;
            root.there = now;
            return;
        }
        const added = now.some(id => !root.there.includes(id));
        const removed = root.there.filter(id => !now.includes(id));
        removed.forEach(id => autoplay.takeBack(id));
        root.there = now;
        if (added || removed.length > 0)
            root.changed(added);
        if (root.locked)
            return;
        const fresh = root.drives.filter(d => !root.known.includes(d.id));
        root.known = now;
        if (root.autoPlay === "nothing")
            return;
        for (const drive of fresh) {
            const volume = root.largest(drive);
            if (root.autoPlay === "open") {
                root.open(volume.device);
                continue;
            }
            const text = volume.locked ? Tr.tr("%1, encrypted. It asks for its password when you open it.") : Tr.tr("%1. Choose what to do with this drive.");
            autoplay.tell(root.title(volume, drive), text.arg(root.size(volume)), "drive-removable-media", {
                about: drive.id,
                buttons: [["default", Tr.tr("Open")], ["eject", Tr.tr("Eject")]],
                pressed: what => what === "eject" ? root.eject(drive.id) : root.open(volume.device)
            });
        }
    }

    onLockedChanged: {
        if (root.locked)
            root.asked = null;
        else if (root.started)
            root.refresh();
    }

    function openPath(path: string): void {
        Paths.openFolder(path);
    }

    function mount(device: string, done: var): void {
        root.error = "";
        helper.call(["devices", "mount", device], said => {
            root.error = said.ok ? "" : said.error;
            done(said);
            root.refresh();
        }, null);
    }

    function open(device: string): void {
        const at = root.find(device);
        if (!at)
            return;
        const name = root.title(at.volume, at.drive);
        if (at.volume.locked) {
            root.refused = "";
            root.asked = { device, name };
        } else if (at.volume.mount !== "") {
            root.openPath(at.volume.mount);
        } else {
            root.mount(device, said => {
                if (said.ok)
                    root.openPath(said.path);
                else
                    autoplay.tell(Tr.tr("%1 cannot be opened").arg(name), said.error, "dialog-warning");
            });
        }
    }

    function unlock(password: string): void {
        if (!root.asked || root.unlocking || password === "")
            return;
        root.unlocking = true;
        root.refused = "";
        helper.call(["devices", "unlock", root.asked.device], said => {
            root.unlocking = false;
            if (said.ok) {
                root.asked = null;
                root.openPath(said.path);
            } else {
                root.refused = said.wrong ? Tr.tr("This password is not right.") : said.error;
            }
            root.refresh();
        }, null, password);
    }

    function dismiss(): void {
        root.asked = null;
    }

    function eject(id: string): void {
        const drive = root.drives.find(d => d.id === id);
        if (!drive || root.ejecting !== "")
            return;
        const name = root.title(root.largest(drive), drive);
        root.ejecting = id;
        root.error = "";
        writing.name = name;
        writing.start();
        ejector.call(["devices", "eject", id], said => {
            writing.stop();
            autoplay.takeBack("writing");
            root.ejecting = "";
            if (said.ok) {
                root.error = "";
                autoplay.tell(Tr.tr("You can take it out"), Tr.tr("%1 can now be safely removed from the computer.").arg(name), "media-eject");
            } else {
                const holders = said.holders ?? [];
                const writers = holders.filter(h => h.writes);
                root.error = writers.length > 0 ? Tr.tr("%1 is still writing to it. Wait until it is done, then try again.").arg(root.programs(writers))
                    : holders.length > 0 ? Tr.tr("%1 is still using it. Close it, then try again.").arg(root.programs(holders))
                    : /busy/i.test(said.error) ? Tr.tr("A program is still using this drive. Close it, then try again.") : said.error;
                autoplay.tell(Tr.tr("Do not take out %1 yet").arg(name), root.error, "dialog-warning");
            }
            root.refresh();
        }, null);
    }

    function readTree(): void {
        helper.call(["devices", "tree"], said => {
            if (said.ok)
                root.tree = said;
        }, null);
    }

    function setAutoPlay(what: string): void {
        root.keep({ autoPlay: what });
    }

    function setOnDesktop(on: bool): void {
        root.keep({ onDesktop: on });
    }

    function setPcOnDesktop(on: bool): void {
        root.keep({ pcOnDesktop: on });
    }

    function keep(part: var): void {
        kept.change(part);
    }

    Kept {
        id: kept

        name: "devices"
    }

    Notices {
        id: autoplay

        app: Tr.tr("AutoPlay")
    }

    Timer {
        id: writing

        property string name: ""

        interval: 1500
        onTriggered: autoplay.tell(Tr.tr("Do not take out %1 yet").arg(writing.name), Tr.tr("Files are still being written to it. It says so when it is done."), "drive-removable-media", { about: "writing", options: ["-w", "-t", "0"] })
    }

    HelperProcess {
        id: ejector

        script: helper.script
    }

    HelperProcess {
        id: helper

        script: `file://${Paths.core}`
    }

    // Only ObjectManager, mount/unlock property changes, and UDisks2 restarts; ignores SMART/housekeeping signals.
    BusWatch {
        service: "org.freedesktop.UDisks2"
        matches: ["org.freedesktop.DBus.ObjectManager InterfacesAdded", "org.freedesktop.DBus.ObjectManager InterfacesRemoved", "org.freedesktop.DBus.Properties PropertiesChanged org.freedesktop.UDisks2.Filesystem", "org.freedesktop.DBus.Properties PropertiesChanged org.freedesktop.UDisks2.Encrypted"]
        onReceived: (member, names) => {
            if (member !== "PropertiesChanged" || names.some(n => ["MountPoints", "CleartextDevice"].includes(n)))
                soon.restart();
        }
    }

    // One stick is a dozen messages
    Timer {
        id: soon

        interval: 400
        onTriggered: root.refresh()
    }

    Component.onCompleted: root.refresh()
}
