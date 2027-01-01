// SPDX-License-Identifier: GPL-3.0-or-later
// The disks, what each volume is called, how it stands and what one may do with it. The faces only draw.
// From: disks.qml, which held this and one of the two drawings
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "kit"

Scope {
    id: root

    property var disks: []
    property var tools: []
    property bool loaded: false
    property string failed: ""
    property string picked: ""
    property string systemName: tr("Local Disk (C:)")
    readonly property bool working: worker.busy
    readonly property string title: tr("Disk Management")
    readonly property var volumes: [].concat(...disks.map(d => d.parts.filter(p => !p.free)))
    readonly property var chosen: volumes.find(v => v.device === picked) ?? null
    readonly property string emptyText: !loaded ? tr("Reading the disks...")
        : failed !== "" ? tr("The disks cannot be read. This needs the service UDisks2 (package udisks2).")
        : disks.length ? "" : tr("No disks found")

    signal asked(question: var)

    function tr(text: string): string {
        return text;
    }

    function size(bytes: real): string {
        return Size.words(bytes);
    }

    function room(p: var): string {
        return p.avail < 0 ? "" : root.size(p.avail);
    }

    // From 0 to 1, -1 when nobody knows
    function left(p: var): real {
        return p.avail < 0 || !p.size ? -1 : p.avail / p.size;
    }

    function diskName(d: var, index: int): string {
        return (d.kind === "cd" ? root.tr("CD-ROM %1") : root.tr("Disk %1")).arg(index);
    }

    function called(p: var): string {
        return p.free ? root.tr("Unallocated") : (p.mounts.includes("/") ? root.systemName : p.label) || p.kind || p.device.replace("/dev/", "");
    }

    function status(p: var): string {
        if (p.locked)
            return root.tr("Encrypted");
        const about = [p.mounts.includes("/") ? root.tr("System") : "", p.mounts.some(m => /^\/(boot|efi)/.test(m)) ? root.tr("Boot") : "", p.swap ? root.tr("Swap") : "", p.ends && !p.mounts.length ? root.tr("Not mounted") : ""].filter(Boolean);
        return about.length ? root.tr("Online (%1)").arg(about.join(", ")) : root.tr("Online");
    }

    function read(): void {
        reader.call(["state"], said => {
            root.loaded = true;
            root.failed = said.ok ? "" : said.error;
            if (root.failed)
                console.warn(`disks: ${root.failed}`);
            if (JSON.stringify(said.disks ?? []) !== JSON.stringify(root.disks))
                root.disks = said.disks ?? [];
            root.tools = said.tools ?? [];
        });
    }

    function run(args: var): void {
        if (root.working)
            return;
        worker.call(args, said => {
            if (!said.ok)
                root.tell(root.title, said.error);
            root.read();
        });
    }

    function tell(title: string, body: string): void {
        root.asked({ title, body, answers: [[root.tr("OK"), null]] });
    }

    function tellFacts(title: string, facts: var, more: string): void {
        root.tell(title, facts.filter(f => f[1]).map(f => `${f[0]}: ${f[1]}`).join("\n") + more);
    }

    function rename(p: var): void {
        root.asked({
            title: root.tr("Change the name of %1").arg(root.called(p)),
            body: root.tr("%1 characters at most.").arg(p.longest),
            prompt: "name",
            value: p.label,
            answers: [[root.tr("OK"), name => {
                if (name !== p.label)
                    root.run(["label", p.key, name]);
            }], [root.tr("Cancel"), null]]
        });
    }

    function properties(p: var): void {
        root.tellFacts(root.called(p), [
            [root.tr("Device"), p.device],
            [root.tr("File system"), p.fs || root.tr("None")],
            [root.tr("Status"), root.status(p)],
            [root.tr("Capacity"), root.size(p.size)],
            [root.tr("Free Space"), root.room(p)],
            [root.tr("Folder"), p.mounts.join(", ")],
            [root.tr("Volume ID"), p.uuid]
        ], p.locked ? "\n\n" + root.tr("Open it in the file manager and type its password.") : "");
    }

    function diskProperties(d: var): void {
        root.tellFacts(d.name || d.device, [
            [root.tr("Device"), d.device],
            [root.tr("Capacity"), root.size(d.size)],
            [root.tr("Partition style"), ({ gpt: "GPT", dos: "MBR" })[d.table] ?? root.tr("None")],
            [root.tr("Connection"), d.bus.toUpperCase()],
            [root.tr("Format"), d.refused || root.tr("Possible")]
        ], "");
    }

    function openTool(): void {
        Quickshell.execDetached([root.tools[0]]);
    }

    function format(d: var): var {
        return {
            text: root.tr("Format..."),
            key: !d?.refused ? "" : d.kind === "removable" ? root.tr("Not possible now") : root.tr("Built in"),
            off: !d || d.refused !== "",
            act: () => Quickshell.execDetached([Quickshell.shellPath("open-format"), d.id])
        };
    }

    function later(text: string): var {
        return { text, key: root.tr("Not yet"), off: true };
    }

    function entries(p: var): var {
        if (p.free)
            return [root.later(root.tr("New Simple Volume...")), root.format(root.disks.find(d => d.id === p.disk))];
        const mounted = p.mounts.length > 0;
        return [
            { text: root.tr("Open"), off: !mounted, act: () => Quickshell.execDetached([Quickshell.shellPath("../files/open"), p.mounts[0]]) },
            mounted ? { text: root.tr("Unmount"), off: p.system, act: () => root.run(["unmount", p.key]) } : { text: root.tr("Mount"), off: !p.ends, act: () => root.run(["mount", p.key]) },
            null,
            { text: root.tr("Change Name..."), off: !p.names, act: () => root.rename(p) },
            { text: root.tr("Mount at start"), checked: p.start, off: p.start ? !p.startOurs : p.system || !p.ends, act: () => root.run(["start", p.key, p.start ? "no" : "yes"]) },
            null,
            root.format(root.disks.find(d => d.id === p.disk)),
            root.later(root.tr("Extend Volume...")),
            root.later(root.tr("Shrink Volume...")),
            root.later(root.tr("Delete Volume...")),
            null,
            { text: root.tr("Properties"), act: () => root.properties(p) }
        ];
    }

    Component.onCompleted: read()

    Helper {
        id: reader

        script: Qt.resolvedUrl("disks.py")
    }

    Helper {
        id: worker

        script: Qt.resolvedUrl("disks.py")
    }

    DiskWatch {
        onChanged: root.read()
    }
}
