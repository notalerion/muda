// SPDX-License-Identifier: GPL-3.0-or-later
// The installed fonts for the settings pages: read when a page asks (load()).
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Scope {
    id: root

    property var tr: text => text
    // Shows a dialog to choose a file: picker(title, patterns, path => ...); null when there is none
    property var picker: null

    // [{ family, faces, own, file }]
    property var list: []
    property bool ready: false
    // The family whose page is open, and { family, faces: [...] } of it
    property string opened: ""
    property var details: null
    property string error: ""
    property string message: ""
    readonly property bool busy: helper.busy
    // Fonts this program knew when it started; a newer one is read from its file
    readonly property var loaded: Qt.fontFamilies()

    function load(): void {
        helper.call(["list"], said => {
            // Without fontconfig's programs: the names at least
            root.list = said.ok && said.fonts.length > 0 ? said.fonts : root.loaded.map(f => ({ family: f, faces: 0, own: false, file: "" }));
            root.ready = true;
        }, null);
    }

    function show(family: string): void {
        root.opened = family;
        root.details = null;
        root.error = "";
        root.message = "";
        helper.call(["info", family], said => root.details = said.ok ? said : { family, faces: [] }, null);
    }

    function install(paths: var): void {
        root.error = "";
        root.message = "";
        helper.call(["install", ...paths.map(p => decodeURIComponent(String(p).replace(/^file:\/\//, "")))], said => {
            root.message = said.added?.length > 0 ? root.tr("Installed: %1").arg(said.added.join(", ")) : "";
            root.error = said.ok ? "" : said.error === "bad" ? root.tr("Not a font: %1").arg(said.names.join(", ")) : said.error;
            root.load();
        }, null);
    }

    function choose(): void {
        root.picker?.(root.tr("Select a font"), ["*.ttf", "*.otf", "*.ttc", "*.otc"], path => root.install([path]));
    }

    function remove(family: string, done: var): void {
        root.error = "";
        helper.call(["remove", family], said => {
            root.error = said.ok ? "" : said.error === "system" ? root.tr("This font belongs to the system.") : said.error;
            root.load();
            done?.(said.ok);
        }, null);
    }

    HelperProcess {
        id: helper

        script: "fonts.py"
    }
}
