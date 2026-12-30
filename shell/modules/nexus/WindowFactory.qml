pragma Singleton

import QtQuick
import Quickshell
import qs.services

Singleton {
    id: root

    // The window opened last, if it is still there
    property var last: null

    // One window for every way in: an open one comes to the front and goes to the page. -1: no page in particular
    function open(page = -1): void {
        const win = root.last;
        if (!win) {
            root.create(null, page >= 0 ? { initialPage: page } : {});
            return;
        }
        const own = Hypr.toplevels.values.find(t => t.title === win.title && Hypr.ipc(t)?.class === "org.quickshell");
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
        if (!comp.createObject(parent ?? dummy, props))
            console.warn(comp.errorString());
    }

    QtObject {
        id: dummy
    }

    // By address: a dozen files that the start of the desktop does not wait for
    property Component comp: null
}
