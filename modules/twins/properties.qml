//@ pragma UseQApplication
//@ pragma AppId muda-properties
//@ pragma ShellId muda-properties
// SPDX-License-Identifier: GPL-3.0-or-later
// Properties of a file, folder, drive, app or several files, with the places and sizes of the
// property sheet of Windows 11 at 100 %. properties/facts.py reads and changes the files.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "kit"
import "properties"

ShellRoot {
    Sheet {
        id: window

        readonly property Texts texts: Texts {}
        property var paths: JSON.parse(Quickshell.env("MUDA_TWIN_FILES") || "[]")
        property var facts: ({ items: [], count: 0 })
        property var counted: ({ files: 0, folders: 0, bytes: 0, disk: 0 })
        property var changes: ({})
        readonly property var item: facts.items.length === 1 && facts.count === 1 ? facts.items[0] : null
        readonly property string kind: item?.app ? "app" : item?.kind ?? "many"
        readonly property string driveName: item?.drive ? item.path === "/" ? `${tr("Local Disk")} (C:)` : `${item.drive.label || tr("Local Disk")} (${item.path})` : ""
        readonly property int mode: changes.mode ?? item?.mode ?? 0

        function change(key: string, value: var, was: var): void {
            const next = Object.assign({}, window.changes, { [key]: value });
            if (value === was)
                delete next[key];
            window.changes = next;
        }

        function setBits(mask: int, on: bool): void {
            window.change("mode", on ? window.mode | mask : window.mode & ~mask, window.item.mode);
        }

        function read(): void {
            sizes.stop();
            helper.call(["info", ...window.paths], got => {
                if (!got.ok)
                    return window.tell(window.tr("Item not found"), got.error, () => Qt.quit());
                window.changes = ({});
                window.paths = got.paths;
                window.facts = got;
                if (window.kind !== "drive")
                    sizes.call(["size", ...got.paths], null, line => window.counted = line);
            });
        }

        function apply(): void {
            window.busy = true;
            const items = window.facts.items.map(i => ({ path: i.path, dev: i.dev, ino: i.ino }));
            helper.call(["apply"], got => {
                window.busy = false;
                if (!got.ok)
                    return window.refuse(got.error);
                if (window.closing)
                    return Qt.quit();
                window.paths = got.paths;
                window.read();
            }, null, JSON.stringify({ items, set: window.changes }) + "\n");
        }

        function refuse(error: string): void {
            window.tell(window.tr("Properties"), error);
        }

        function chooseApp(): void {
            helper.call(["apps", window.item.path], got => got.ok ? chooser.show(got) : window.refuse(got.error));
        }

        // Reads only the program again; what the user is changing stays
        function openWith(app: var): void {
            helper.call(["default", window.item.path, app.id], got => {
                if (!got.ok)
                    window.refuse(got.error ?? window.tr("The app could not be set"));
            });
            helper.call(["info", ...window.paths], got => {
                if (got.ok)
                    window.facts = got;
            });
        }

        function askEnding(then: var): void {
            const ending = name => /[^.].*\.([^.]*)$/.exec(name)?.[1] ?? "";
            const name = window.changes.name;
            if (name === undefined || window.item.kind !== "file" || ending(name) === ending(window.item.name))
                return then();
            question.ask({ title: window.tr("Rename"), body: window.tr("If you change a file name extension, the file might become unusable.\n\nAre you sure you want to change it?"), answers: [[window.tr("Yes"), then], [window.tr("No"), null]] });
        }

        function askFolders(then: var): void {
            const readOnly = window.changes.readonly;
            if (readOnly === undefined || !window.facts.items.some(i => i.kind === "folder"))
                return then();
            question.ask({ title: window.tr("Confirm Attribute Changes"), body: window.tr("You have chosen to make the following attribute changes:\n\n      %1\n\nThis applies to all files in the folder and its subfolders.").arg(readOnly ? window.tr("read-only") : window.tr("unset read-only")), answers: [[window.tr("OK"), then], [window.tr("Cancel"), null]] });
        }

        implicitWidth: 363
        implicitHeight: 512
        name: item ? tr("%1 Properties").arg(driveName || item.app?.name || item.name) : facts.items.length ? tr("%1, ... Properties").arg(facts.items[0].name) : tr("Properties")
        pictures: kind === "drive" ? ["drive-harddisk"]
            : kind === "app" ? [item.app.icon, "application-x-executable"]
            : [...item?.icons ?? [], kind === "folder" ? "folder" : "text-x-generic"]
        ready: facts.items.length > 0
        dirty: Object.keys(changes).length > 0
        tabs: [
            { id: "general", text: tr("General"), page: "General.qml", there: true },
            { id: "shortcut", text: tr("Shortcut"), page: "Starter.qml", there: kind === "app" },
            { id: "security", text: tr("Security"), page: "Security.qml", there: item !== null && !item.link },
            { id: "details", text: tr("Details"), page: "Details.qml", there: item !== null && kind !== "drive" },
            { id: "older", text: tr("Previous Versions"), page: "Versions.qml", there: Boolean(item?.older?.length) }
        ].filter(t => t.there)
        onWrite: askEnding(() => askFolders(() => apply()))
        Component.onCompleted: read()

        Helper {
            id: helper

            script: Qt.resolvedUrl("properties/facts.py")
        }

        Helper {
            id: sizes

            script: Qt.resolvedUrl("properties/facts.py")
        }

        AppList {
            id: chooser

            ui: window
            title: window.item?.ext ? window.tr("Select a default app for .%1 files").arg(window.item.ext) : window.tr("Select a default app for this kind of file")
            answer: window.tr("Set default")
            onPicked: app => window.openWith(app)
        }
    }
}
