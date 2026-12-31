// SPDX-License-Identifier: GPL-3.0-or-later
// From: ../../task-manager/Monitor.qml and hypr/hyprland/icons.lua
// icon(name or path), program(desktop id or window class, icon of its entry), idOf(window class): "" when there is none.
// The picture of a program where the shell does not run, out of the list that the shell writes (AppIcons.qml, plugins/muda-core).
// Without the list the icon theme answers. The list has some 16000 names: it is searched as text and not taken apart.
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "appNames.js" as Names

Singleton {
    id: root

    property var list: ({ text: "", known: new Map() })
    readonly property string generic: Names.address(/"generic": "([^"]+)"/.exec(root.list.text)?.[1] ?? "") || Quickshell.iconPath("application-x-executable", true)

    function once(name: string, make: var): string {
        const known = root.list.known;
        if (!known.has(name))
            known.set(name, make());
        return known.get(name);
    }

    function section(name: string): string {
        const text = root.list.text, first = text.indexOf(`"${name}": {`);
        return first < 0 ? "" : text.slice(first, text.indexOf('"}', first) + 1);
    }

    function value(sectionName: string, keys: var): string {
        return root.once(`${sectionName}\n${keys.join("\n")}`, () => {
            const text = root.once(sectionName, () => root.section(sectionName));
            const mark = keys.map(key => `${JSON.stringify(key)}: "`).find(m => text.includes(m));
            const from = mark ? text.indexOf(mark) + mark.length : 0;
            return mark ? text.slice(from, text.indexOf('"', from)) : "";
        });
    }

    function idOf(name: string): string {
        return root.value("ids", Names.spellings(name));
    }

    function icon(name: string): string {
        if (!name)
            return "";
        if (name.startsWith("/"))
            return Names.address(root.value("icons", [name]) || name);
        return Names.address(root.value("icons", Names.spellings(name))) || Quickshell.iconPath(name, true);
    }

    function program(name: string, iconName: string): string {
        const names = Names.spellings(name);
        return Names.address(root.value("classes", names)) || root.icon(iconName) || Names.address(root.value("apps", names));
    }

    FileView {
        path: `${Quickshell.env("XDG_CACHE_HOME") || `${Quickshell.env("HOME")}/.cache`}/muda/app-icons.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const read = text();
            if (read.trim().endsWith("}"))
                root.list = { text: read, known: new Map() };
        }
    }
}
