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
    function open(page = -1): void {
        const win = root.last;
        if (!win) {
            root.create(null, page >= 0 ? { initialPage: page } : {});
            return;
        }
        const own = root.toplevelOf(win);
        if (page >= 0)
            win.show(page);
        if (!own)
            return;
        if (Hypr.isMinimized(own))
            Hypr.restoreWindow(own.address);
        else
            Hypr.focusWindow(own.address);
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
