// SPDX-License-Identifier: GPL-3.0-or-later
// Drives, phones and cameras that are plugged in and taken out (UDisks2 and udev, events only), and the list for the device page.
// A new drive is told; before somebody asks it is mounted only for reading, for a moment, to see whether a camera wrote on it. Not while the screen is locked: then it waits.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Caelestia.Services
import Caelestia.I18n
import qs.services
import qs.utils
import "known.js" as Tables

Scope {
    id: root

    required property var apps

    readonly property bool locked: SessionManager.locked

    // [{ id, name, usb, nodes, plugged, volumes: [{ device, label, fs, size, mount, locked, readOnly }] }], readOnly: "drive", "fault" or empty
    property var drives: []
    // [{ id, name, kind, address, place }], place: its folder in /sys, kind: "files", "apple" or "camera"
    property var phones: []
    property bool available: false
    property string error: ""
    // The drive that is being taken out
    property string ejecting: ""

    // The encrypted drive whose password is asked for: { device, drive, name }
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
    // Any USB device came or went
    signal usbChanged

    property bool started: false
    property var there: []
    // Drives that were seen
    property var known: []
    // { node: when }: a write that did not reach a drive that is still in the list
    property var lostWrites: ({})
    // Drives that went without a lost write; the log may still tell of one
    property var justGone: []
    property bool phonesStarted: false
    readonly property var photosButton: ["photos", Tr.tr("Bring the new photos over")]
    property var knownPhones: []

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

    function limit(drive: var): string {
        return drive.volumes.find(v => v.readOnly !== "")?.readOnly ?? "";
    }

    // One line under a drive, empty when it can be written on
    function limitText(drive: var): string {
        return ({
                drive: Tr.tr("Can only be read: its slide is locked, or it is worn out"),
                fault: Tr.tr("Can only be read since a fault. Copy your files first")
            })[root.limit(drive)] ?? "";
    }

    function wayOut(limit: string): string {
        return limit === "fault" ? Tr.tr("The system found a fault on it. Copy what you need to another place, then let Disk Management look at it.") : Tr.tr("If it has a small slide at its side, move it and plug it in again. If not, copy what is on it and take a new one.");
    }

    function tellLimit(drive: var, volume: var): void {
        const fault = volume.readOnly === "fault";
        autoplay.tell(Tr.tr("%1 can only be read now").arg(root.title(volume, drive)), `${Tr.tr("What was copied last may be missing.")} ${root.wayOut(volume.readOnly)}`, "dialog-warning", {
            about: drive.id,
            options: ["-u", "critical"],
            buttons: fault ? [["default", Tr.tr("Open Disk Management")]] : [],
            pressed: () => Quickshell.execDetached([`${Paths.modules}/disk-management/open`])
        });
    }

    function tellNewLimits(before: var): void {
        for (const drive of root.drives) {
            const old = before.find(d => d.id === drive.id)?.volumes ?? [];
            const turned = drive.volumes.find(v => v.readOnly !== "" && old.some(o => o.device === v.device && o.readOnly === ""));
            if (turned)
                root.tellLimit(drive, turned);
        }
    }

    // The watch over all disks found a fault: true when it lies on one of these drives, which tell it themselves
    function takesFault(place: string): bool {
        const ours = root.drives.some(d => d.volumes.some(v => v.mount === place));
        if (ours)
            root.refresh();
        return ours;
    }

    function nearestWindow(pids: var): var {
        const windows = Object.entries(Hypr.windowFacts).map(([address, f]) => Object.assign({}, f.ipc, { address }));
        const ours = pids.indexOf(Quickshell.processId);
        const near = (ours < 0 ? pids : pids.slice(0, ours)).find(pid => windows.some(w => w.pid === pid));
        return near === undefined ? null : windows.filter(w => w.pid === near).sort((a, b) => a.focusHistoryID - b.focusHistoryID)[0];
    }

    function programs(holders: var): var {
        const all = holders.map(h => {
            if (h.pids[0] === Quickshell.processId)
                return { name: "Muda", icon: "", window: "" };
            const window = root.nearestWindow(h.pids);
            const id = window?.class || h.name;
            return { name: root.apps.identity(id).name, icon: root.apps.iconFor(id), window: window?.address ?? "" };
        }).sort((a, b) => (b.window !== "") - (a.window !== ""));
        return all.filter((p, i) => all.findIndex(o => o.name === p.name) === i);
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
            const before = root.drives;
            const went = before.filter(d => d.plugged > 0 && !said.drives.some(n => n.plugged === d.plugged));
            const closed = before.some(root.isOpen) && !said.drives.some(root.isOpen);
            if (went.length > 0 || closed)
                afterwards.restart();
            root.drives = said.drives;
            went.forEach(d => root.gone(d));
            root.tellNewLimits(before);
            root.arrivals();
        }, null);
    }

    function isOpen(drive: var): bool {
        return drive.volumes.some(v => v.mount !== "");
    }

    function gone(drive: var): void {
        const lost = drive.nodes.some(n => Date.now() - (root.lostWrites[n] ?? 0) < afterwards.interval);
        root.lostWrites = Tables.gather(Object.entries(root.lostWrites).filter(([n]) => !drive.nodes.includes(n)));
        if (lost)
            root.tellTooEarly(drive);
        else
            root.justGone = [...root.justGone, drive];
    }

    function writeLost(node: string): void {
        const drive = root.justGone.find(d => d.nodes.includes(node));
        if (drive) {
            root.justGone = root.justGone.filter(d => d !== drive);
            root.tellTooEarly(drive);
        } else if (root.drives.some(d => d.nodes.includes(node))) {
            root.lostWrites = Object.assign({}, root.lostWrites, { [node]: Date.now() });
        }
    }

    function tellTooEarly(drive: var): void {
        const name = root.title(root.largest(drive), drive);
        autoplay.tell(Tr.tr("%1 went away while files were being written to it").arg(name), Tr.tr("What was copied last may be missing or broken. Plug it in again and look."), "dialog-warning", { options: ["-u", "critical", "-t", "0"] });
    }

    function waitsFor(asked: var): bool {
        const at = root.find(asked.device);
        return at !== null && at.drive.id === asked.drive && at.volume.locked;
    }

    function same(one: var, other: var): bool {
        return one?.device === other?.device && one?.drive === other?.drive;
    }

    function arrivals(): void {
        const now = root.drives.map(d => d.id);
        if (root.asked && !root.unlocking && !root.waitsFor(root.asked))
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
        if (removed.includes(untilFree.drive))
            root.forgetBusy();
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
            if (root.isOpen(drive))
                continue;
            const volume = root.largest(drive);
            if (root.autoPlay === "open" && !(root.asked && volume.locked)) {
                root.open(volume.device);
                if (root.limit(drive) !== "")
                    autoplay.tell(Tr.tr("%1 can only be read").arg(root.title(volume, drive)), root.wayOut(root.limit(drive)), "drive-removable-media", { about: drive.id });
                continue;
            }
            if (["vfat", "exfat"].includes(volume.fs))
                helper.call(["devices", "photos", volume.device], said => root.tellDrive(drive, said.photos === true), null);
            else
                root.tellDrive(drive, false);
        }
    }

    function tellDrive(drive: var, photos: bool): void {
        if (!root.there.includes(drive.id))
            return;
        const volume = root.largest(drive);
        const text = volume.locked ? Tr.tr("%1, encrypted. It asks for its password when you open it.") : Tr.tr("%1. Choose what to do with this drive.");
        const acts = {
            photos: () => root.bringPhotos(volume.device),
            eject: () => root.eject(drive.id)
        };
        const limit = root.limit(drive);
        const reading = limit === "" ? "" : ` ${Tr.tr("It can only be read.")} ${root.wayOut(limit)}`;
        autoplay.tell(root.title(volume, drive), text.arg(root.size(volume)) + reading, photos ? "camera-photo" : "drive-removable-media", {
            about: drive.id,
            buttons: [...(photos ? [root.photosButton] : []), ["default", Tr.tr("Open")], ["eject", Tr.tr("Eject")]],
            pressed: what => {
                const act = acts[what] ?? (() => root.open(volume.device));
                act();
            }
        });
    }

    readonly property var afterRestart: ({
            buttons: [["restart", Tr.tr("Restart")]],
            pressed: what => {
                if (what === "restart")
                    Leaving.leave("reboot");
            }
        })

    function tellClosed(name: string, said: var): void {
        const title = Tr.tr("%1 cannot be opened").arg(name);
        if (said.restart)
            autoplay.tell(title, Tr.tr("The system was updated. It works after a restart."), "system-reboot", root.afterRestart);
        else
            autoplay.tell(title, said.error, "dialog-warning");
    }

    function tellOnceWhatWaitsForRestart(): void {
        const places = plugs.added;
        if (root.locked || places.length === 0)
            return;
        plugs.added = [];
        helper.call(["devices", "undriven", ...places], said => {
            if (!said.ok || said.names.length === 0 || kept.values.restartTold === said.boot)
                return;
            kept.change({ restartTold: said.boot });
            autoplay.tell(Tr.tr("It works after a restart"), Tr.tr("The system was updated. Until the computer is restarted, %1 cannot be used.").arg(said.names[0]), "system-reboot", root.afterRestart);
        }, null);
    }

    function photosWindow(where: string): void {
        Quickshell.execDetached([`${Paths.modules}/photos/open`, where]);
    }

    function bringPhotos(device: string): void {
        const at = root.find(device);
        if (at)
            root.whenMounted(at, root.photosWindow);
    }

    function whenMounted(at: var, show: var): void {
        if (at.volume.mount !== "") {
            show(at.volume.mount);
            return;
        }
        root.mount(at.volume.device, said => {
            if (said.ok)
                show(said.path);
            else
                root.tellClosed(root.title(at.volume, at.drive), said);
        });
    }

    function refreshPhones(): void {
        helper.call(["devices", "phones"], said => {
            if (!said.ok)
                return;
            root.phones = said.phones;
            root.phoneArrivals();
        }, null);
    }

    function phoneArrivals(): void {
        const now = root.phones.map(p => p.id);
        if (!root.phonesStarted) {
            root.phonesStarted = true;
            root.knownPhones = now;
            return;
        }
        if (root.locked)
            return;
        const fresh = root.phones.filter(p => !root.knownPhones.includes(p.id));
        root.knownPhones = [...root.knownPhones, ...fresh.map(p => p.id)];
        if (root.knownPhones.some(id => !now.includes(id)))
            away.restart();
        else
            away.stop();
        if (fresh.length > 0)
            root.changed(true);
        if (root.autoPlay === "nothing")
            return;
        for (const phone of fresh) {
            if (root.autoPlay === "open")
                root.openPath(phone.address);
            else
                root.tellPhone(phone);
        }
    }

    function tellPhone(phone: var): void {
        const words = {
            files: Tr.tr("Choose what to do with this device. If it is a phone: unlock the phone and allow the access to its files."),
            apple: Tr.tr("To see its pictures, unlock it and tap Trust on its screen."),
            camera: Tr.tr("Choose what to do with this camera.")
        };
        const camera = phone.kind === "camera";
        autoplay.tell(phone.name || (camera ? Tr.tr("Camera") : Tr.tr("Phone")), words[phone.kind], camera ? "camera-photo" : "phone", {
            about: phone.id,
            buttons: [root.photosButton, ["default", Tr.tr("Open")]],
            pressed: what => what === "photos" ? root.photosWindow(phone.place) : root.openPath(phone.address)
        });
    }

    onLockedChanged: {
        if (root.locked) {
            root.asked = null;
            return;
        }
        if (root.started)
            root.refresh();
        if (root.phonesStarted)
            root.refreshPhones();
        root.tellOnceWhatWaitsForRestart();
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
        if (at.volume.locked) {
            root.refused = "";
            root.asked = { device, drive: at.drive.id, name: root.title(at.volume, at.drive) };
        } else {
            root.whenMounted(at, root.openPath);
        }
    }

    function unlock(password: string, asked: var): void {
        if (!root.asked || !root.same(root.asked, asked) || !root.waitsFor(asked) || root.unlocking || password === "")
            return;
        root.unlocking = true;
        root.refused = "";
        helper.call(["devices", "unlock", asked.device], said => {
            root.unlocking = false;
            const still = root.same(root.asked, asked);
            if (said.ok) {
                if (still)
                    root.asked = null;
                root.openPath(said.path);
            } else if (still) {
                root.refused = said.wrong ? Tr.tr("This password is not right.") : said.error;
            }
            root.refresh();
        }, null, password);
    }

    function dismiss(): void {
        root.asked = null;
    }

    // asksBeforeEject(drive, go): true when somebody else calls go()
    property var asksBeforeEject: () => false

    function eject(id: string): void {
        const drive = root.drives.find(d => d.id === id);
        if (drive && root.ejecting === "" && !root.asksBeforeEject(drive, () => root.takeOut(id)))
            root.takeOut(id);
    }

    function takeOut(id: string): void {
        const drive = root.drives.find(d => d.id === id);
        if (!drive || root.ejecting !== "")
            return;
        const name = root.title(root.largest(drive), drive);
        root.forgetBusy();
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
                root.tellBusy(id, name, said);
            }
            root.refresh();
        }, null);
    }

    function tellBusy(id: string, name: string, said: var): void {
        const holders = said.holders ?? [];
        const writers = holders.filter(h => h.writes);
        const programs = root.programs(writers.length > 0 ? writers : holders);
        const names = programs.slice(0, 3).map(p => p.name).join(", ");
        root.error = writers.length > 0 ? Tr.tr("%1 is still writing to it. Wait until it is done, then try again.").arg(names)
            : holders.length > 0 ? Tr.tr("%1 is still using it. Close it, then try again.").arg(names)
            : /busy/i.test(said.error) ? Tr.tr("Another account or the system is still using this drive. Try again in a moment.") : said.error;
        const shown = programs.filter(p => p.window !== "").slice(0, 2);
        const picture = String(programs[0]?.icon ?? "").replace(/^file:\/\//, "").replace(/^image:\/\/icon\/([^?]*).*$/, "$1");
        autoplay.tell(Tr.tr("Do not take out %1 yet").arg(name), root.error, picture || "dialog-warning", {
            about: "busy",
            buttons: [...shown.map(p => [p.window, shown.length > 1 ? Tr.tr("Show %1").arg(p.name) : Tr.tr("Show")]), ["again", Tr.tr("Try again")]],
            pressed: what => what === "again" ? root.takeOut(id) : Hypr.bringWindow(what)
        });
        if (holders.length === 0)
            return;
        untilFree.drive = id;
        untilFree.name = name;
        untilFree.windows = holders.map(h => root.nearestWindow(h.pids)?.address ?? "");
        untilFree.running = true;
    }

    function forgetBusy(): void {
        autoplay.takeBack("busy");
        untilFree.drive = "";
        untilFree.running = false;
    }

    function tellFree(id: string, name: string): void {
        root.forgetBusy();
        autoplay.tell(Tr.tr("%1 is not in use any more").arg(name), Tr.tr("Eject it before you take it out."), "media-eject", {
            about: "busy",
            buttons: [["again", Tr.tr("Eject")]],
            pressed: () => root.takeOut(id)
        });
    }

    function readTree(): void {
        helper.call(["devices", "tree"], said => {
            if (said.ok)
                root.tree = said;
        }, null);
    }

    function setAutoPlay(what: string): void {
        kept.change({ autoPlay: what });
    }

    function setOnDesktop(on: bool): void {
        kept.change({ onDesktop: on });
    }

    function setPcOnDesktop(on: bool): void {
        kept.change({ pcOnDesktop: on });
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

    Process {
        id: untilFree

        property string drive: ""
        property string name: ""
        property var windows: []

        command: [Paths.core, "devices", "free", untilFree.drive]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                if (untilFree.drive !== "" && JSON.parse(line).ok)
                    root.tellFree(untilFree.drive, untilFree.name);
            }
        }
    }

    Connections {
        target: Hyprland
        enabled: untilFree.running

        function onRawEvent(event: HyprlandEvent): void {
            const mayHaveLeftTheFolder = event.name === "windowtitle";
            if (mayHaveLeftTheFolder && untilFree.windows.includes(event.data))
                untilFree.write("\n");
        }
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
        matches: ["org.freedesktop.DBus.ObjectManager InterfacesAdded", "org.freedesktop.DBus.ObjectManager InterfacesRemoved", "org.freedesktop.DBus.Properties PropertiesChanged org.freedesktop.UDisks2.Filesystem", "org.freedesktop.DBus.Properties PropertiesChanged org.freedesktop.UDisks2.Encrypted", "org.freedesktop.DBus.Properties PropertiesChanged org.freedesktop.UDisks2.Block"]
        onReceived: (member, names) => {
            if (member !== "PropertiesChanged" || names.some(n => ["MountPoints", "CleartextDevice", "ReadOnly"].includes(n)))
                soon.restart();
        }
    }

    // The kernel tells it in its log only: https://github.com/torvalds/linux/blob/v6.18/fs/fat/misc.c, fs/exfat/misc.c, fs/ext4/super.c, fs/btrfs/messages.c
    // Lost writes: block/blk-mq.c (blk_print_req_error), fs/buffer.c. A "lost sync page write" is no sign: closing a FAT or exFAT drive that is gone writes one, also at rest (fs/fat/inode.c, fat_put_super)
    Process {
        id: faultsInTheLog

        running: afterwards.running || root.drives.some(d => d.volumes.some(v => v.mount !== "" && v.readOnly === ""))
        command: ["setpriv", "--pdeathsig", "TERM", "journalctl", "--quiet", "--dmesg", "--follow", "--lines=0", "--output=cat", "--grep=set read-only|filesystem read-only|forced readonly|lost async page write|op 0x1:"]
        stdout: SplitParser {
            onRead: line => {
                const node = line.match(/ dev ([^ ,]+),.*(lost async page write|op 0x1:)/)?.[1];
                if (node)
                    root.writeLost(node);
                soon.restart();
            }
        }
    }

    Timer {
        id: afterwards

        interval: 60000
        onTriggered: root.justGone = []
    }

    // One stick is a dozen messages
    Timer {
        id: soon

        interval: 400
        onTriggered: root.refresh()
    }

    Companion {
        id: plugs

        property var added: []

        wanted: root.autoPlay !== "nothing"
        command: ["setpriv", "--pdeathsig", "TERM", "udevadm", "monitor", "--udev", "--subsystem-match=usb/usb_device"]
        onBack: phonesSoon.restart()
        stdout: SplitParser {
            onRead: line => {
                const [, what, place] = line.match(/ (add|remove) +(\S+)/) ?? [];
                if (!what)
                    return;
                plugs.added = plugs.added.filter(p => p !== place);
                if (what === "add")
                    plugs.added = [...plugs.added, place];
                phonesSoon.restart();
            }
        }
    }

    Timer {
        id: phonesSoon

        interval: 400
        onTriggered: {
            root.refreshPhones();
            root.tellOnceWhatWaitsForRestart();
            root.usbChanged();
        }
    }

    // A phone goes and comes back by itself when it is allowed: https://invent.kde.org/network/kio-extras/-/blob/v26.12.0/mtp/kiod_module/kmtpd.cpp, deviceRemoved
    Timer {
        id: away

        interval: 10000
        onTriggered: {
            const now = root.phones.map(p => p.id);
            root.knownPhones.filter(id => !now.includes(id)).forEach(id => autoplay.takeBack(id));
            root.knownPhones = root.knownPhones.filter(id => now.includes(id));
        }
    }

    Component.onCompleted: {
        root.refresh();
        root.refreshPhones();
    }
}
