// SPDX-License-Identifier: GPL-3.0-or-later
// New: `picking` of NetworkSignIn.qml, which files to send, fonts and presets had borrowed
pragma Singleton

import Quickshell
import Caelestia.Models

Singleton {
    id: root

    property var asked: null

    function ask(title: string, patterns: var, done: var): void {
        root.asked = { title, patterns, kinds: 0, done };
    }

    function picture(title: string, moving: bool, done: var): void {
        root.asked = { title, patterns: [], kinds: FileSystemModel.Images | (moving ? FileSystemModel.Videos : 0), done };
    }

    function folder(title: string, done: var): void {
        root.asked = { title, patterns: [], kinds: FileSystemModel.Dirs, done };
    }

    function answer(path: string): void {
        const done = root.asked?.done;
        root.asked = null;
        done?.(path);
    }
}
