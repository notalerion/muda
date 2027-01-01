// SPDX-License-Identifier: GPL-3.0-or-later
// New: shell/profiles/services/layouts.qml passwordNote, asked of Hyprland here: this window runs without the shell
// What the keyboard says of itself under a field for a password, never what is typed
import QtQuick
import Quickshell.Hyprland

Word {
    id: root

    required property bool wanted
    property var board: null

    function look(): void {
        if (root.wanted)
            asker.call(["-j", "devices"], said => {
                root.board = said.ok ? JSON.parse(said.text).keyboards.find(k => k.main) ?? null : null;
            });
    }

    onWantedChanged: root.look()
    Component.onCompleted: root.look()

    visible: root.wanted && text !== ""
    wrapMode: Text.Wrap
    text: [root.board?.capsLock ? Desk.tr("Caps Lock is on") : "", String(root.board?.layout ?? "").includes(",") ? Desk.tr("Keyboard layout: %1").arg(root.board.active_keymap) : ""].filter(Boolean).join(" · ")

    Helper {
        id: asker

        script: "hyprctl"
        text: true
        limit: 5
    }

    Connections {
        target: Hyprland
        enabled: root.wanted

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "activelayout")
                root.look();
        }
    }
}
