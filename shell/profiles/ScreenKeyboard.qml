// SPDX-License-Identifier: GPL-3.0-or-later
// Loaded by its address: a shell without the compiled Caelestia.Keyboard starts all the same.
// From: shell/profiles/services/polkit.qml
import QtQuick
import Quickshell
import qs.services

Loader {
    id: root

    required property var services
    readonly property bool wanted: ScreenKeys.on

    function follow(): void {
        if (root.wanted)
            root.setSource(Quickshell.shellPath("modules/screenkeys/Board.qml"), { services: root.services });
        else
            root.source = "";
    }

    Component.onCompleted: {
        root.follow();
        root.wantedChanged.connect(root.follow);
    }
    onStatusChanged: ScreenKeys.partMissing = status === Loader.Error
}
