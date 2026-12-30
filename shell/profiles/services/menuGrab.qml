// SPDX-License-Identifier: GPL-3.0-or-later
// Open menus take the keys, and a click elsewhere closes them. Parts must not know Hyprland, so it is here.
// Same file in shell/profiles/services and prototype/profiles/services.
import QtQuick
import Quickshell
import Quickshell.Hyprland

Scope {
    id: root

    property var windows: []

    signal cleared()

    // The menu first, it gets the keys; then windows whose clicks do not close it
    function hold(added: var): void {
        root.windows = [...added, ...root.windows.filter(w => !added.includes(w))];
    }

    function drop(gone: var): void {
        root.windows = root.windows.filter(w => !gone.includes(w));
    }

    HyprlandFocusGrab {
        active: root.windows.length > 0
        windows: root.windows
        onCleared: root.cleared()
    }
}
