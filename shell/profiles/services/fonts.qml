// SPDX-License-Identifier: GPL-3.0-or-later
// The installed fonts for the settings pages: read when a page asks (load()).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.services

Scope {
    id: root

    // [{ family, faces, own, file }]
    property var list: []
    property bool ready: false
    // One sentence: which font of documents is shown in which other, "" when none is
    property string standIns: ""
    // The family whose page is open, and { family, faces: [...] } of it
    property string opened: ""
    property var details: null
    // A file that is looked at: { path, ok, title, installed, picture }
    property var file: null
    property string error: ""
    property string message: ""
    readonly property bool busy: helper.busy
    // Fonts this program knows, once a page asked; a newer one is read from its file
    property var loaded: []

    function load(): void {
        if (root.loaded.length === 0)
            root.loaded = Qt.fontFamilies();
        helper.call(["list"], said => {
            // Without fontconfig's programs: the names at least
            root.list = said.ok && said.fonts.length > 0 ? said.fonts : root.loaded.map(f => ({ family: f, faces: 0, own: false, file: "" }));
            const pairs = (said.standIns ?? []).map(s => Tr.tr("%1 in %2").arg(s.family).arg(s.by));
            root.standIns = pairs.length > 0 ? Tr.tr("Not installed, shown in a font of the same width: %1").arg(pairs.join(", ")) : "";
            root.ready = true;
        }, null);
    }

    function show(family: string): void {
        root.opened = family;
        root.details = null;
        root.error = "";
        root.message = "";
        helper.call(["info", family], said => {
            if (family === root.opened)
                root.details = said.ok ? said : { family, faces: [] };
        }, null);
    }

    function look(path: string, ink: color): void {
        helper.call(["look", path, String(Qt.rgba(ink.r, ink.g, ink.b, 1)), Tr.tr("The quick brown fox jumps over the lazy dog")], said => root.file = Object.assign({ path }, said), null);
    }

    function install(paths: var): void {
        root.error = "";
        root.message = "";
        helper.call(["install", ...paths.map(p => decodeURIComponent(String(p).replace(/^file:\/\//, "")))], said => {
            root.message = said.added?.length > 0 ? Tr.tr("Installed: %1").arg(said.added.join(", ")) : "";
            root.error = said.ok ? "" : said.error === "bad" ? Tr.tr("Not a font: %1").arg(said.names.join(", ")) : said.error;
            root.load();
        }, null);
    }

    function choose(): void {
        FilePick.ask(Tr.tr("Select a font"), ["*.ttf", "*.otf", "*.ttc", "*.otc"], path => root.install([path]));
    }

    function remove(family: string, done: var): void {
        root.error = "";
        helper.call(["remove", family], said => {
            root.error = said.ok ? "" : said.error === "system" ? Tr.tr("This font belongs to the system.") : said.error;
            root.load();
            done?.(said.ok);
        }, null);
    }

    HelperProcess {
        id: helper

        script: "fonts.py"
    }
}
