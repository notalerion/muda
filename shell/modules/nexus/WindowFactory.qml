pragma Singleton

import QtQuick
import Quickshell
import qs.services
import qs.utils

Singleton {
    id: root

    // The window opened last, if it is still there
    property var last: null

    property int count: 0

    function opened(win: var): void {
        root.last = win;
        root.count += 1;
        Broom.opened();
    }

    function closed(win: var): void {
        if (root.last === win)
            root.last = null;
        root.count -= 1;
        if (root.count === 0) {
            root.comp?.destroy();
            root.comp = null;
        }
        Broom.closed();
    }

    function toplevelOf(win: var): var {
        return Hypr.toplevels.values.find(t => t.title === win.title && t.wayland?.appId === "org.quickshell") ?? null;
    }

    // One window for every way in: an open one comes to the front and goes to the page. -1: no page in particular
    function open(page = -1, inner = "", program = null): void {
        const win = root.last;
        if (!win) {
            root.create(null, page >= 0 ? { initialPage: page, initialInner: inner, initialProgram: program } : {});
            return;
        }
        const own = root.toplevelOf(win);
        if (page >= 0)
            win.show(page, inner, program);
        if (!own)
            return;
        if (Hypr.isMinimized(own))
            Hypr.restoreWindow(own.address);
        else
            Hypr.focusWindow(own.address);
    }

    function keyOf(page): string {
        return String(page ?? "").trim().toLowerCase();
    }

    // The number of a page in this style, by its name; -1 for a name that no page has
    function findPage(page) {
        const key = root.keyOf(page);
        if (key === "")
            return -1;
        const own = SettingsKit.pageIndex(key);
        if (own >= 0)
            return own;
        const number = Number(key);
        const index = Number.isFinite(number) ? Math.max(0, Math.min(PageRegistry.pages.length - 1, Math.floor(number))) : PageRegistry.indexOf(key);
        const replaced = SettingsKit.replacement(index);
        return replaced >= 0 ? replaced : index;
    }

    function findPageOrFirst(page) {
        const at = root.findPage(page);
        return at < 0 && root.keyOf(page) !== "" ? 0 : at;
    }

    // The page below another one that a name means; null where it has a place of its own in this style
    function innerPage(name) {
        const key = root.keyOf(name);
        const page = SettingsKit.pageIndex(key) >= 0 ? null : PageRegistry.target(key);
        return page?.parent ? page : null;
    }

    function openPage(page, program = null): void {
        root.open(root.findPageOrFirst(page), root.innerPage(page)?.file ?? "", program);
    }

    // Always one more
    function create(parent: Item, props: var): void {
        comp = comp ?? Qt.createComponent(Qt.resolvedUrl("SettingsWindow.qml"), Component.PreferSynchronous, root);
        const screen = Quickshell.screens.find(s => s.name === Hypr.focusedMonitor?.name) ?? Quickshell.screens[0];
        if (!comp.createObject(parent ?? dummy, Object.assign({ screen }, props)))
            console.warn(comp.errorString());
    }

    QtObject {
        id: dummy
    }

    // By address: a dozen files that the start of the desktop does not wait for
    property Component comp: null
}
