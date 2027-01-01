// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at LockWords.qml, gone since. Whether the keyboard of the laptop rests beside another one, told by hypr/hyprland/laptop_keys.lua
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n

Singleton {
    id: root

    property var told: ({})
    readonly property bool there: root.told.there === true
    readonly property bool rests: root.told.rests === true
    readonly property string wayBack: root.rests ? Tr.tr("Hold Escape for three seconds to use the laptop's keyboard") : ""

    FileView {
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/hypr/${Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")}/muda-laptop-keys.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.told = JSON.parse(text())
        onLoadFailed: root.told = {}
    }
}
