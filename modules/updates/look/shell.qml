// SPDX-License-Identifier: GPL-3.0-or-later
// Loads every part of the styles once, without showing any, in a process of its own (updates.py check).
// Nothing is created, so nothing reaches the screen. One line for each that does not load
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    FileView {
        path: Quickshell.env("MUDA_PARTS") ?? ""
        onLoaded: {
            for (const file of text().split("\n").filter(Boolean)) {
                const part = Qt.createComponent(`file://${file}`, Component.PreferSynchronous);
                if (part.status !== Component.Ready)
                    console.warn(`PART-BROKEN ${file} ${part.errorString().trim().split("\n").pop()}`);
                part.destroy();
            }
            console.warn("PARTS-LOOKED");
            Qt.quit();
        }
    }
}
