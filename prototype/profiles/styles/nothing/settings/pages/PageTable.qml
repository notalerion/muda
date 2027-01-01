// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import qs.pieces

// The pages that have a place of their own in this style, and the one word for each in the column
StylePages {
    id: root

    folder: Qt.resolvedUrl(".").toString().replace(/\/$/, "")
    list: [
        { index: 1002, name: "bluetooth", label: root.tr("Bluetooth"), word: root.tr("Devices"), icon: "bluetooth" },
        { index: 1003, name: "network", icon: "wifi" },
        { index: 1006, name: "accounts", icon: "person" },
        { index: 1024, name: "sound", label: root.tr("Sound"), word: root.tr("Audio"), icon: "volume_up" },
        { index: 1048, name: "controllers", label: root.tr("Controllers"), word: root.tr("Gamepads"), icon: "games", category: "connectivity" },
        { index: 1083, name: "camera", icon: "camera", category: "connectivity" },
        { index: 1086, name: "special-keys", word: root.tr("Keys"), icon: "keyboard", category: "system" },
        { index: 1082, name: "hardware", shared: "hardware/MachinePage.qml", label: root.tr("Fans"), icon: "speed", category: "system" },
        { index: 1081, name: "lights", icon: "lightbulb", category: "system" },
        { index: 1009, name: "accessibility", word: root.tr("Text"), icon: "text_size", category: "appearance" },
        { index: 1020, name: "display", icon: "monitor" },
        { index: 1023, name: "storage", icon: "hard_drive", category: "system" },
        { index: 1100, name: "care", icon: "build" },
        { index: 1079, name: "known", label: root.tr("Places"), icon: "bookmark", category: "connectivity" },
        { index: 1022, name: "power", icon: "power" },
        { index: 1054, name: "taskbar", file: "BarPage.qml", label: root.tr("Bar"), icon: "dock_to_bottom", category: "appearance" },
        { index: 1051, name: "colors", file: "ColorsPage.qml", label: root.tr("Colors"), icon: "palette", category: "appearance" },
        { index: 1055, name: "fonts", icon: "font", category: "appearance" },
        { index: 1043, name: "startup", word: root.tr("Startup"), icon: "play_circle", category: "system" },
        { index: 1090, name: "date-time", word: root.tr("Time"), icon: "schedule", category: "system" },
        { index: 1056, name: "language", word: root.tr("Region"), icon: "globe", category: "system" },
        { index: 1011, name: "updates", label: root.tr("System update"), word: root.tr("Updates"), icon: "update" },
        { index: 1010, name: "privacy", icon: "security" },
        { index: 1130, name: "again", word: root.tr("Sets"), icon: "history" },
        { index: 1131, name: "games", icon: "games" },
        { index: 1135, name: "captures", word: root.tr("Captures"), icon: "camera" },
        { index: 1132, name: "touch", word: root.tr("Gestures"), icon: "mouse" },
        { index: 1137, name: "program-keys", icon: "keyboard", parent: 1056 },
        { index: 1093, name: "app-access", icon: "security", parent: 1010, titled: true },
        { index: 1097, name: "internet", icon: "globe", parent: 1010 },
        { index: 1096, name: "diagnostics", word: root.tr("Health"), icon: "speed", category: "system" },
        { index: 1095, name: "security", icon: "lock" }
    ]

    readonly property var shellWords: ({
        appearance: root.tr("Look"),
        plugins: root.tr("Plugins"),
        panels: root.tr("Panels"),
        styles: root.tr("Styles"),
        "shared-desk": root.tr("Desk"),
        hardware: root.tr("Input"),
        near: root.tr("Phone")
    })

    function navPages(): var {
        return root.own.filter(p => !p.parent).map(p => ({
                    origIndex: p.index,
                    label: p.label,
                    word: p.word ?? p.label,
                    icon: p.icon,
                    category: p.category,
                    description: p.description,
                    words: p.words
                }));
    }
}
