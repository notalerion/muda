// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at programData.qml, the same way of asking a helper
// What a program from Flathub may reach, and switches for it (rights.py).
import QtQuick
import Quickshell
import Caelestia.I18n
import Caelestia.Models
import qs.services

Scope {
    id: root

    property string entry: ""
    // The answer of `rights.py look`, null while it looks
    property var seen: null
    property string error: ""
    readonly property bool busy: changer.busy
    readonly property bool boxed: root.seen?.flatpak === true
    readonly property bool changed: root.boxed && root.seen.changed

    readonly property var places: ({
            all: Tr.tr("All your files"),
            documents: Tr.tr("Your documents"),
            downloads: Tr.tr("Your downloads"),
            pictures: Tr.tr("Your pictures"),
            music: Tr.tr("Your music"),
            videos: Tr.tr("Your videos"),
            desktop: Tr.tr("The files on your desktop"),
            drives: Tr.tr("Drives that you plug in")
        })
    readonly property var words: ({
            unsure: Tr.tr("This program is not in the menu any more."),
            gone: Tr.tr("This folder is not there any more."),
            reserved: Tr.tr("This folder belongs to the system. Flatpak gives it to no program."),
            hidden: Tr.tr("This folder holds settings of other programs, so it is not given here."),
            home: Tr.tr("That would be all your files. Choose a folder in it."),
            letters: Tr.tr("The name of this folder has a letter that Flatpak cannot take, such as : or ;. Rename it and try again.")
        })

    // [{ place, title, text, on, added }]
    readonly property var files: (root.seen?.files ?? []).map(f => ({
                place: f.place,
                title: root.places[f.kind] ?? f.name,
                text: !f.on ? Tr.tr("Not allowed") : f.write ? Tr.tr("Can read and change") : Tr.tr("Can only read"),
                on: f.on,
                added: f.added
            }))
    readonly property bool onlyOpened: root.boxed && !root.seen.free && !root.files.some(f => f.on)
    readonly property string about: {
        if (root.seen === null)
            return Tr.tr("Looking...");
        if (!root.boxed)
            return root.seen.ok === false ? "" : Tr.tr("This program has no borders: it can read and change all your files and use the internet, as every program that does not come from Flathub.");
        if (root.seen.free)
            return Tr.tr("This program can start others outside of its borders, so what is switched off here does not hold it for sure.");
        return "";
    }
    readonly property string more: root.boxed ? [root.seen.devices ? Tr.tr("It can use the camera and all other devices.") : "", root.seen.sound ? Tr.tr("It can play sound and use the microphone.") : "", root.onlyOpened ? Tr.tr("Of your files it sees only what you open with it.") : Tr.tr("What you open with it, it may read too."), Tr.tr("A change counts when the program is started again.")].filter(Boolean).join(" ") : ""

    function explain(word: string): string {
        return root.words[word] ?? Tr.tr("That did not work: %1").arg(word);
    }

    function look(entry: string): void {
        root.entry = entry;
        root.seen = null;
        root.error = "";
        if (entry !== "")
            reader.call(["look", entry], said => root.take(entry, said));
    }

    function take(entry: string, said: var): void {
        if (entry !== root.entry)
            return;
        root.error = said.ok ? "" : root.explain(said.error);
        if (said.ok || root.seen === null)
            root.seen = said;
        else
            root.seen = Object.assign({}, root.seen);
    }

    function change(verb: string, entry: string, args: var): void {
        root.error = "";
        changer.call([verb, entry, ...args], said => root.take(entry, said));
    }

    function setFiles(place: string, on: bool): void {
        root.change("files", root.entry, [on ? "on" : "off", place]);
    }

    function setNetwork(on: bool): void {
        root.change("network", root.entry, [on ? "on" : "off"]);
    }

    function asItCame(): void {
        root.change("back", root.entry, []);
    }

    function addFolder(): void {
        const entry = root.entry;
        FilePick.asked = {
            title: Tr.tr("Choose a folder that this program may read and change"),
            patterns: [],
            kinds: FileSystemModel.Dirs,
            done: folder => root.change("add", entry, [folder])
        };
    }

    HelperProcess {
        id: reader

        script: "rights.py"
        latest: true
    }

    HelperProcess {
        id: changer

        script: "rights.py"
    }
}
