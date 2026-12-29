// Adapted from end-4/dots-hyprland (waffle/onScreenDisplay/BrightnessOSD.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick

OSDValue {
    id: root

    required property var services
    required property string screenName

    property real level: root.services?.brightness ? Number(root.services.brightness.levelFor(root.screenName)) : 1.0

    iconName: "weather-sunny"
    value: root.level
    showNumber: false

    Connections {
        target: root.services?.brightness ?? null

        function onLevelChanged(changedScreen: string): void {
            if (changedScreen === "" || changedScreen === root.screenName) {
                root.level = Number(root.services.brightness.levelFor(root.screenName));
                if (root.autoClose)
                    root.timer.restart();
            }
        }
    }
}
