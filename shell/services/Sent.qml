pragma Singleton
// SPDX-License-Identifier: GPL-3.0-or-later
// What Hyprland is told only for a while. It forgets it when it reads its configuration again; then all of it is said again.
// What is kept in a file is not here: Lua reads that itself while Hyprland loads (hypr/hyprland/hidden.lua, animations.lua).
// New: looked at registerLayerRule of hyprextras.cpp, which does this for the layer rules of Caelestia
import QtQuick
import Quickshell
import qs.services

Singleton {
    id: root

    property var parts: ({})

    // `say` tells Hyprland again how it is now; null: nothing to say any more
    function hold(name: string, say: var): void {
        if (say)
            root.parts[name] = say;
        else
            delete root.parts[name];
    }

    Connections {
        target: Hypr

        function onConfigReloaded(): void {
            for (const say of Object.values(root.parts))
                say();
        }
    }
}
