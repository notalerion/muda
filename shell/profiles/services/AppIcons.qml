// SPDX-License-Identifier: GPL-3.0-or-later
// The one icon lookup of all styles. plugins/muda-core reads the disk, this answers from its list.
// Same file in shell/profiles/services and prototype/profiles/services (tests/offscreen/app-icons).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Scope {
    id: root

    readonly property string home: String(Quickshell.env("HOME") || "")
    readonly property string file: `${Quickshell.env("XDG_CACHE_HOME") || `${home}/.cache`}/muda/app-icons.json`
    readonly property string themeState: `${Quickshell.env("XDG_STATE_HOME") || `${home}/.local/state`}/muda/theme-state.json`
    readonly property string program: `${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/../build/plugins/muda-core`
    // The very first start has no list for some seconds: until then Qt's own lookup answers
    property bool ready: false
    property var index: ({ style: "", classes: {}, icons: {}, apps: {}, ids: {}, generic: "" })
    // Set by apps.qml with the style. The list says in "classes" which picture each window has
    property string style: ""
    property string mode: "dark"
    onModeChanged: use(style, roles)
    property var roles: ({})

    // Shown for a program that nobody knows. Never empty, never a letter
    readonly property string generic: address(index.generic) || Qt.resolvedUrl("application.svg").toString()

    readonly property var browsers: ({ chrome: "google-chrome", brave: "brave-browser", vivaldi: "vivaldi-stable", msedge: "microsoft-edge", chromium: "chromium", crx: "google-chrome" })

    function address(path: string): string {
        return path ? `file://${path.split("/").map(encodeURIComponent).join("/")}` : "";
    }

    function has(map: var, key: string): string {
        return Object.prototype.hasOwnProperty.call(map, key) ? map[key] : "";
    }

    // The ways to write one name, the exact one first
    function spellings(name: string): list<string> {
        const low = name.trim().toLowerCase();
        const bare = low.replace(/\.(desktop|png|svgz?|xpm|ico|exe|appimage)$/, "");
        const base = bare.slice(bare.lastIndexOf("/") + 1);
        const plain = base.replace(/[-_ ]v?\d+(\.\d+)*$/, ""); // gimp-3.0
        const out = [low, bare, base, base.replace(/ /g, "-"), base.slice(base.lastIndexOf(".") + 1), plain];
        return out.filter((n, i) => n !== "" && out.indexOf(n) === i);
    }

    // An icon by its name or address, "" when there is none
    function icon(name: string): string {
        const raw = String(name ?? "").trim();
        if (raw === "")
            return "";
        if (/^https?:/.test(raw)) // nothing may make the shell load a page
            return "";
        const themed = /^image:\/\/icon\/([^?]+)/.exec(raw);
        if (!themed && /^(image|file|qrc|qs|data):/.test(raw))
            return raw;
        if (raw.startsWith("/"))
            return address(has(index.icons, raw) || raw);
        for (const key of spellings(themed ? decodeURIComponent(themed[1]) : raw)) {
            const hit = has(index.icons, key);
            if (hit)
                return address(hit);
        }
        return ready ? "" : String(Quickshell.iconPath(themed ? themed[1] : raw, true) || "");
    }

    // The picture of a window class or desktop id in this style. "" while the list is of another style
    function classIcon(name: string): string {
        if (index.style !== style || !index.classes || /[/:]/.test(String(name ?? ""))) // an address is no class
            return "";
        for (const key of spellings(String(name ?? ""))) {
            const hit = has(index.classes, key);
            if (hit)
                return address(hit);
        }
        return "";
    }

    function use(nextStyle: string, nextRoles: var): void {
        if (style === nextStyle && JSON.stringify(roles) === JSON.stringify(nextRoles) && (ready || scan.running))
            return;
        style = nextStyle;
        roles = nextRoles;
        if (scan.running) {
            scan.again = true;
        } else {
            wait.stop();
            scan.running = true;
        }
    }

    function take(raw: string): void {
        try {
            const data = JSON.parse(raw);
            if (data.icons && data.apps && data.ids) {
                index = data;
                ready = true;
            }
        } catch (e) {
            console.warn(`[icons] unreadable list: ${e}`);
        }
    }

    // The .desktop id of a window class, "" when unknown
    function idOf(windowClass: string): string {
        for (const key of spellings(String(windowClass ?? ""))) {
            const hit = has(index.ids, key);
            if (hit)
                return hit;
        }
        return "";
    }

    // An application by desktop id, window class, program or name. "" when there is none
    function app(name: string): string {
        const raw = String(name ?? "").trim();
        if (/^(\/|[a-z]+:\/)/i.test(raw))
            return icon(raw);
        for (const key of spellings(raw)) {
            const hit = has(index.apps, key);
            if (hit)
                return address(hit);
        }
        if (!ready) {
            const early = raw ? (DesktopEntries.byId(raw) ?? DesktopEntries.heuristicLookup(raw))?.icon ?? "" : "";
            const hit = early !== raw ? icon(early) : "";
            if (hit)
                return hit;
        }
        const steam = /^steam_app_(\d+)$/i.exec(raw);
        if (steam)
            return icon(`steam_icon_${steam[1]}`) || icon("steam");
        const found = icon(raw);
        if (found)
            return found;
        // Web apps without a .desktop file of their own: chrome-example.com__-Default, crx_abc
        const web = /^(chrome|brave|vivaldi|msedge|chromium|crx)[-_]/i.exec(raw);
        return web ? icon(browsers[web[1].toLowerCase()]) : ""; // not app(): brave-browser would ask itself for ever
    }

    // An icon of the tray. One with its own folder or picture is loaded as the app sent it
    function tray(source: string, id: string, title: string): string {
        if (source !== "" && (source.includes("?path=") || !source.startsWith("image://icon/")))
            return source;
        return icon(source) || app(id) || app(title);
    }

    function refresh(): void {
        wait.restart();
    }

    // Installing writes many files; look once when it is quiet
    Timer {
        id: wait

        property bool initial: true

        running: true
        interval: initial ? 150 : 1500
        onTriggered: {
            initial = false;
            if (scan.running)
                wait.restart();
            else
                scan.running = true;
        }
    }

    Process {
        id: scan

        property bool again: false

        command: ["nice", "-n", "15", root.program, "app-icons", root.file, "--generic", Qt.resolvedUrl("application.svg").toString().replace(/^file:\/\//, ""), "--style", root.style, "--mode", root.mode, "--roles", JSON.stringify(root.roles)]
        onStarted: again = false
        onExited: {
            if (again) // the style changed meanwhile
                wait.restart();
        }
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "changed")
                    list.reload();
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "")
                    console.warn(`[icons] ${text.trim().split("\n").pop()}`);
            }
        }
    }

    // Now, not in a moment: the taskbar comes next, and would ask Qt's own lookup for every picture and then ask again
    Component.onCompleted: list.text()

    FileView {
        id: list

        path: root.file
        blockLoading: true
        printErrors: false
        onLoaded: root.take(text())
    }

    // Another style brings another icon theme
    FileView {
        path: root.themeState
        watchChanges: true
        printErrors: false
        onFileChanged: root.refresh()
    }

    Connections {
        target: Programs

        function onRevisionChanged(): void {
            root.refresh();
        }
    }
}
