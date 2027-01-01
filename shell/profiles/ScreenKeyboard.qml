// SPDX-License-Identifier: GPL-3.0-or-later
// Loaded by its address: a shell without the compiled Caelestia.Keyboard starts all the same.
import QtQuick
import Quickshell
import qs.components
import qs.services

OpenedPart {
    required property var services

    asked: ScreenKeys.on
    file: Quickshell.shellPath("modules/screenkeys/Board.qml")
    given: ({ services })
    onStatusChanged: ScreenKeys.partMissing = status === Loader.Error
}
