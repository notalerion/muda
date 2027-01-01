// SPDX-License-Identifier: GPL-3.0-or-later
// "Always open here": the screen and desktop on which a program opens. hypr/hyprland/program_places.lua reads the same file.
// New: looked at multitasking.qml, and openAgain.qml, which keeps the places of one session
import QtQuick
import Caelestia.I18n
import qs.services
import qs.utils
import "displays.js" as Screens

QtObject {
    id: root

    required property var wm
    required property var apps
    required property var taskbar
    required property var displays

    // [{ class, screen, desktop }], screen as in displays.json: its description, not its socket
    readonly property var list: kept.values.programs
    // The same in words: [{ class, name, where }]
    readonly property var shown: root.list.map(p => ({ "class": p.class, name: root.apps.identity(p.class).name || p.class, where: root.whereOf(p) }))

    readonly property Kept file: Kept {
        id: kept

        name: "program-places"
        standards: ({ programs: [] })
        onSaved: Hypr.extras.message('eval require("hyprland.program_places").read()')
    }

    function plain(key: string): string {
        return Screens.withoutSum(key.replace(/@[\w-]+$/, ""));
    }

    function whereOf(place: var): string {
        const wanted = root.plain(place.screen);
        const screen = root.displays.list.find(s => s.key === place.screen) ?? root.displays.list.find(s => root.plain(s.key) === wanted);
        return screen ? Tr.tr("Desktop %1 on %2").arg(place.desktop).arg(root.taskbar.screenText(screen))
            : Tr.tr("Desktop %1 on %2, which is not connected").arg(place.desktop).arg(wanted.replace(/^desc:/, ""));
    }

    function placeOf(w: var): var {
        const screen = root.displays.list.find(s => s.name === w.monitor);
        const desktop = Hypr.desktopNumber(w.workspaceId);
        return screen && desktop > 0 ? { "class": w.appId, screen: screen.key, desktop } : null;
    }

    function forget(classes: var): void {
        kept.change({ programs: root.list.filter(p => !classes.includes(p.class)) });
    }

    // The line in the menu of a program's button in the bar (taskbar.qml), null where there is nothing to choose
    function lineFor(button: var): var {
        const chosen = root.list.map(p => p.class).filter(c => root.taskbar.programOf(c, true).appId === button.appId);
        if (chosen.length > 0)
            return { text: Tr.tr("Always open here"), checked: true, action: () => root.forget(chosen) };
        const last = button.windows.filter(w => !w.isMinimized && w.appId !== "" && w.appId !== "org.quickshell")
            .sort((a, b) => a.focusHistoryId - b.focusHistoryId)[0];
        const place = last ? root.placeOf(last) : null;
        return place ? { text: Tr.tr("Always open here"), checked: false, action: () => kept.change({ programs: [...root.list, place] }) } : null;
    }
}
