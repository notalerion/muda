// Adapted from end-4/dots-hyprland (waffle/onScreenDisplay/VolumeOSD.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

OSDValue {
    id: root

    required property var services

    iconName: WIcons.volumeIcon
    value: Number(root.services?.audio?.volume ?? 0)
    showNumber: true

    Connections {
        target: root.services?.audio ?? null

        function onVolumeChanged(): void {
            if (root.autoClose)
                root.timer.restart();
        }

        function onMutedChanged(): void {
            if (root.autoClose)
                root.timer.restart();
        }
    }
}
