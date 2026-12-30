// SPDX-License-Identifier: GPL-3.0-or-later
// Drives that are plugged in and taken out (UDisks2, events only), and the list for the device page.
// A new drive is mounted and a notice offers to open it; not while the screen is locked: then it waits.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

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

    // What a new drive does: "ask", "open" or "nothing" (it is not even mounted)
    property string autoPlay: "ask"
    property bool onDesktop: false
    // The icon "This PC" on the desktop
    property bool pcOnDesktop: true

    // { computer, groups }: read when a page asks
    property var tree: ({ computer: "", groups: [] })

    property bool started: false
    property var known: [] // devices that were seen

    function title(volume: var, drive: var): string {
        return volume.label || drive?.name || root.tr("USB Drive");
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
        helper.call(["drives"], said => {
            root.available = said.ok;
            if (!said.ok)
                return;
            root.drives = said.drives;
            root.arrivals();
        }, null);
    }

    function arrivals(): void {
        const now = [].concat(...root.drives.map(d => d.volumes.map(v => v.device)));
        // What was there at login is not new
        if (!root.started) {
            root.started = true;
            root.known = now;
            return;
        }
        if (root.locked)
            return;
        const fresh = now.filter(d => !root.known.includes(d));
        root.known = now;
        if (root.autoPlay === "nothing")
            return;
        for (const device of fresh) {
            const { drive, volume } = root.find(device);
            if (volume.locked) {
                root.tell(root.title(volume, drive), root.tr("This drive is encrypted. Open it in the file manager and type its password."), "drive-removable-media", [], null);
            } else {
                root.mount(device, path => {
                    if (root.autoPlay === "open")
                        root.openPath(path);
                    else
                        root.tell(root.title(volume, drive), root.tr("Choose what to do with this drive."), "drive-removable-media", [["default", root.tr("Open")], ["none", root.tr("Do nothing")]], () => root.openPath(path));
                });
            }
        }
    }

    onLockedChanged: {
        if (!root.locked && root.started)
            root.refresh();
    }

    function openPath(path: string): void {
        Quickshell.execDetached([`${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/files/open`, path]);
    }

    function mount(device: string, done: var): void {
        root.error = "";
        helper.call(["mount", device], said => {
            root.error = said.ok ? "" : said.error;
            if (said.ok)
                done?.(said.path);
            root.refresh();
        }, null);
    }

    function open(device: string): void {
        const v = root.find(device)?.volume;
        if (!v)
            return;
        if (v.mount !== "")
            root.openPath(v.mount);
        else
            root.mount(device, root.openPath);
    }

    function eject(id: string): void {
        const drive = root.drives.find(d => d.id === id);
        if (!drive || root.ejecting !== "")
            return;
        const name = root.title(drive.volumes[0], drive);
        root.ejecting = id;
        root.error = "";
        helper.call(["eject", id], said => {
            root.ejecting = "";
            root.error = said.ok ? "" : said.error;
            if (said.ok)
                root.tell(root.tr("Safe To Remove Hardware"), root.tr("%1 can now be safely removed from the computer.").arg(name), "media-eject", [], null);
            else
                root.tell(root.tr("Problem Ejecting %1").arg(name), /busy/i.test(said.error) ? root.tr("A program is still using this drive. Close it, then try again.") : said.error, "dialog-warning", [], null);
            root.refresh();
        }, null);
    }

    function readTree(): void {
        helper.call(["tree"], said => {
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

    function tell(title: string, text: string, icon: string, actions: var, chosen: var): void {
        const args = [].concat(...actions.map(a => ["-A", `${a[0]}=${a[1]}`]));
        notice.createObject(root, {
            chosen,
            // The name of a drive is written by whoever made it: it must not become markup
            command: ["notify-send", "-a", root.tr("AutoPlay"), "-i", icon, ...args, "--", title, text.replace(/&/g, "&amp;").replace(/</g, "&lt;")]
        });
    }

    Component {
        id: notice

        Process {
            id: proc

            property var chosen: null

            running: true
            stdout: StdioCollector {
                id: answer
            }
            onExited: { // qmllint disable signal-handler-parameters
                if (answer.text.trim() === "default")
                    proc.chosen?.();
                proc.destroy();
            }
        }
    }

    HelperProcess {
        id: helper

        script: "devices.py"
    }

    // Only ObjectManager, mount/unlock property changes, and UDisks2 restarts; ignores SMART/housekeeping signals.
    Process {
        running: true
        command: [
            "dbus-monitor", "--system",
            "type='signal',sender='org.freedesktop.UDisks2',interface='org.freedesktop.DBus.ObjectManager'",
            "type='signal',sender='org.freedesktop.UDisks2',interface='org.freedesktop.DBus.Properties',arg0='org.freedesktop.UDisks2.Filesystem'",
            "type='signal',sender='org.freedesktop.UDisks2',interface='org.freedesktop.DBus.Properties',arg0='org.freedesktop.UDisks2.Encrypted'",
            "type='signal',sender='org.freedesktop.DBus',interface='org.freedesktop.DBus',member='NameOwnerChanged',arg0='org.freedesktop.UDisks2'"
        ]
        stdout: SplitParser {
            onRead: line => {
                if (/InterfacesAdded|InterfacesRemoved|MountPoints|CleartextDevice|NameOwnerChanged/.test(line))
                    soon.restart();
            }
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
