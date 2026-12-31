// SPDX-License-Identifier: GPL-3.0-or-later
// One file of choices as JSON: read once, taken again when another program changes it, written whole soon after a change.
// New: looked at JsonAdapter of Quickshell (wants every key declared, writes over a file it cannot read) and SettingsFile.cpp (Caelestia)
import QtQuick
import Quickshell.Io

FileView {
    id: root

    required property string name
    property string folder: Paths.kept
    // One higher only when an older Muda would misread the file
    property int version: 1
    // What counts for a key that is missing or of another kind; never written into the file
    property var standards: ({})

    property var stored: ({})
    readonly property var values: root.withStandards(root.stored)
    // Read, or found missing
    property bool settled: false
    // From a newer Muda, or closed to us: changes last until the shell ends
    property bool readOnly: false

    property bool damaged: false
    property bool reading: true
    property var unwritten: []

    // At the start, with the standards when there is no file, and when it was changed from outside, not after a change of our own
    signal read(values: var)

    // The named keys; `undefined` takes one away
    function change(part: var): void {
        root.take(before => root.only(Object.assign({}, before, part), (key, value) => value !== undefined));
    }

    function put(whole: var): void {
        root.take(() => whole);
    }

    function take(step: var): void {
        if (root.reading)
            root.waitForJob();
        root.stored = step(root.stored);
        root.unwritten = [...root.unwritten, step];
        if (!pause.running)
            root.write();
    }

    function write(): void {
        if (root.reading)
            root.waitForJob();
        if (root.damaged && !root.readOnly) {
            aside.path = `${root.path}.damaged-${Qt.formatDateTime(new Date(), "yyyyMMdd-HHmmss")}`;
            aside.setData(root.data());
        }
        root.unwritten = [];
        if (root.readOnly)
            return;
        root.damaged = false;
        const text = JSON.stringify(root.version > 1 ? Object.assign({}, root.stored, { version: root.version }) : root.stored, null, 2);
        root.setText(text);
        good.setText(text);
        pause.restart();
    }

    function parsed(text: string): var {
        try {
            return JSON.parse(text);
        } catch (e) {
            return undefined;
        }
    }

    function only(from: var, fits: var): var {
        return Object.keys(from).filter(key => fits(key, from[key])).reduce((out, key) => Object.assign(out, { [key]: from[key] }), {});
    }

    function withStandards(stored: var): var {
        if (stored === null)
            return root.standards;
        if (typeof stored !== "object" || Array.isArray(stored))
            return stored;
        const kind = value => Array.isArray(value) ? "list" : typeof value;
        return Object.assign({}, root.standards, root.only(stored, (key, value) => !(key in root.standards) || kind(value) === kind(root.standards[key])));
    }

    function found(kept: var): void {
        const same = JSON.stringify(kept) === JSON.stringify(root.stored);
        if (!same)
            root.stored = kept;
        if (same && root.settled)
            return;
        pause.restart(); // FileView forgets a write that is begun inside its own signal: operationFinished(), src/io/fileview.cpp
        root.read(root.values);
    }

    readonly property Timer pause: Timer {
        id: pause

        interval: 300
        onTriggered: {
            if (root.unwritten.length > 0)
                root.write();
        }
    }

    readonly property FileView good: FileView {
        id: good

        path: `${root.folder}/good/${root.name}${root.version > 1 ? `.${root.version}` : ""}.json`
        preload: false
        blockLoading: true
        atomicWrites: true
        printErrors: false
    }

    readonly property FileView aside: FileView {
        id: aside

        preload: false
        blockWrites: true
        printErrors: false
        onSaveFailed: root.readOnly = true
    }

    path: `${root.folder}/${root.name}.json`
    atomicWrites: true
    printErrors: false
    watchChanges: true
    onFileChanged: {
        root.reading = true;
        root.reload();
    }
    onLoaded: {
        root.reading = false;
        const kept = root.parsed(root.text());
        root.damaged = kept === undefined;
        root.readOnly = Number(kept?.version) > root.version;
        if (!root.damaged && !root.readOnly)
            root.found(root.unwritten.reduce((before, step) => step(before), kept));
        else if (!root.settled) {
            console.warn(`${root.path} ${root.damaged ? "is damaged" : "is from a newer Muda"}: the last good one counts`);
            root.found(root.parsed(good.text()) ?? {});
        }
        root.settled = true;
    }
    onLoadFailed: error => {
        root.reading = false;
        if (!root.settled) {
            root.readOnly = error !== FileViewError.FileNotFound;
            root.found({});
        }
        root.settled = true;
    }
    onSaved: {
        if (root.reading)
            Qt.callLater(root.reload);
    }
    onSaveFailed: error => {
        root.reading = false;
        console.warn(`${root.path} cannot be written: ${FileViewError.toString(error)}`);
    }

    Component.onDestruction: {
        root.blockWrites = good.blockWrites = true;
        if (root.unwritten.length > 0)
            root.write();
        else
            root.waitForJob();
    }
}
