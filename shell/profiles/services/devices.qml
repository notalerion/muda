// SPDX-License-Identifier: GPL-3.0-or-later
// Drives that are plugged in and taken out (UDisks2, events only), and the list for the device page.
// A new drive is told, nothing is mounted before somebody asks; not while the screen is locked: then it waits.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Services

Scope {
    id: root

    property bool locked: false
    property var tr: text => text
    // How the shell starts a program of the user
    property var launcher: command => Quickshell.execDetached(command)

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
    property string autoPlay: "ask"
    property bool onDesktop: false
    // The icon "This PC" on the desktop
    property bool pcOnDesktop: true

    // { computer, groups }: read when a page asks
    property var tree: ({ computer: "", groups: [] })

    // Something was plugged in or taken out, also while the screen is locked
    signal changed(added: bool)

    property bool started: false
    property var there: []
    property var known: [] // drives that were seen

    function title(volume: var, drive: var): string {
        return volume.label || drive?.name || root.tr("USB Drive");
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
        const added = now.some(id => !root.there.includes(id)), removed = root.there.some(id => !now.includes(id));
        root.there = now;
        if (added || removed)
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
            const text = volume.locked ? root.tr("%1, encrypted. It asks for its password when you open it.") : root.tr("%1. Choose what to do with this drive.");
            root.tell(root.title(volume, drive), text.arg(root.size(volume)), "drive-removable-media", [["default", root.tr("Open")], ["eject", root.tr("Eject")]],
                what => what === "eject" ? root.eject(drive.id) : root.open(volume.device), drive.id);
        }
    }

    onLockedChanged: {
        if (root.locked)
            root.asked = null;
        else if (root.started)
            root.refresh();
    }

    function openPath(path: string): void {
        Quickshell.execDetached([`${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/files/open`, path]);
    }

    function mount(device: string, done: var): void {
        root.error = "";
        helper.call(["devices", "mount", device], said => {
            root.error = said.ok ? "" : said.error;
            if (said.ok)
                done?.(said.path);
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
            helper.call(["devices", "mount", device], said => {
                root.error = said.ok ? "" : said.error;
                if (said.ok)
                    root.openPath(said.path);
                else
                    root.tell(root.tr("%1 cannot be opened").arg(name), said.error, "dialog-warning", [], null, "");
                root.refresh();
            }, null);
        }
    }

    function unlock(password: string): void {
        if (!root.asked || root.unlocking || password === "")
            return;
        root.unlocking = true;
        root.refused = "";
        opener.password = password;
        opener.command = [helper.program, "devices", "unlock", root.asked.device];
        opener.stdinEnabled = true;
        opener.running = true;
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
            wait.signal(2);
            root.ejecting = "";
            if (said.ok) {
                root.error = "";
                root.tell(root.tr("You can take it out"), root.tr("%1 can now be safely removed from the computer.").arg(name), "media-eject", [], null, "");
            } else {
                const holders = said.holders ?? [];
                const writers = holders.filter(h => h.writes);
                root.error = writers.length > 0 ? root.tr("%1 is still writing to it. Wait until it is done, then try again.").arg(root.programs(writers))
                    : holders.length > 0 ? root.tr("%1 is still using it. Close it, then try again.").arg(root.programs(holders))
                    : /busy/i.test(said.error) ? root.tr("A program is still using this drive. Close it, then try again.") : said.error;
                root.tell(root.tr("Do not take out %1 yet").arg(name), root.error, "dialog-warning", [], null, "");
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
        root.autoPlay = what;
        root.save();
    }

    function setOnDesktop(on: bool): void {
        root.onDesktop = on;
        root.save();
    }

    function setPcOnDesktop(on: bool): void {
        root.pcOnDesktop = on;
        root.save();
    }

    function save(): void {
        settings.setText(JSON.stringify({ autoPlay: root.autoPlay, onDesktop: root.onDesktop, pcOnDesktop: root.pcOnDesktop }));
    }

    // The name of a drive is written by whoever made it: it must not become markup
    function plain(text: string): string {
        return text.replace(/&/g, "&amp;").replace(/</g, "&lt;");
    }

    function tell(title: string, text: string, icon: string, actions: var, chosen: var, drive: string): void {
        const args = [].concat(...actions.map(a => ["-A", `${a[0]}=${a[1]}`]));
        notice.createObject(root, {
            chosen,
            drive,
            command: ["notify-send", "-a", root.tr("AutoPlay"), "-i", icon, ...args, "--", title, root.plain(text)]
        });
    }

    Component {
        id: notice

        Process {
            id: proc

            property var chosen: null
            property string drive: ""
            readonly property bool gone: proc.drive !== "" && !root.drives.some(d => d.id === proc.drive)

            onGoneChanged: {
                if (proc.gone)
                    proc.signal(2);
            }
            running: true
            stdout: StdioCollector {
                id: answer
            }
            onExited: { // qmllint disable signal-handler-parameters
                const what = answer.text.trim();
                if (what !== "")
                    proc.chosen?.(what);
                proc.destroy();
            }
        }
    }

    Timer {
        id: writing

        property string name: ""

        interval: 1500
        onTriggered: wait.running = true
    }

    Process {
        id: wait

        command: ["notify-send", "-w", "-t", "0", "-a", root.tr("AutoPlay"), "-i", "drive-removable-media", "--", root.tr("Do not take out %1 yet").arg(writing.name), root.plain(root.tr("Files are still being written to it. It says so when it is done."))]
    }

    Process {
        id: opener

        property string password: ""

        onStarted: {
            opener.write(opener.password);
            opener.password = "";
            opener.stdinEnabled = false;
        }
        stdout: StdioCollector {
            id: opened
        }
        onExited: { // qmllint disable signal-handler-parameters
            let said = { ok: false, error: "No answer" };
            try {
                said = JSON.parse(opened.text);
            } catch (e) {}
            opener.password = "";
            root.unlocking = false;
            if (said.ok) {
                root.asked = null;
                root.openPath(said.path);
            } else {
                root.refused = said.wrong ? root.tr("This password is not right.") : said.error;
            }
            root.refresh();
        }
    }

    HelperProcess {
        id: ejector

        script: helper.script
    }

    HelperProcess {
        id: helper

        readonly property string program: helper.script.replace(/^file:\/\//, "")

        script: `file://${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/../build/plugins/muda-core`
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

    FileView {
        id: settings

        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/devices.json`
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const kept = JSON.parse(text());
                if (["ask", "open", "nothing"].includes(kept.autoPlay))
                    root.autoPlay = kept.autoPlay;
                root.onDesktop = kept.onDesktop === true;
                root.pcOnDesktop = kept.pcOnDesktop !== false;
            } catch (e) {}
        }
    }

    Component.onCompleted: root.refresh()
}
