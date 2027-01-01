// SPDX-License-Identifier: GPL-3.0-or-later
// The signs of Services and the store: the owner's own Segoe Fluent Icons when `open` found it, else the free Fluent icon in icons/
import QtQuick
import "../kit" as Kit

Kit.Icon {
    id: root

    property var ui: null
    readonly property int usual: ({
            "menu": 0xe700, "search": 0xe721, "more": 0xe712, "check": 0xe73e, "dismiss": 0xe711, "back": 0xe72b, "down": 0xe74b,
            "chevron-right": 0xe76c, "chevron-down": 0xe70d, "chevron-up": 0xe70e, "play": 0xe768, "stop": 0xe71a, "restart": 0xe777,
            "services": 0xea86, "ports": 0xe839, "log": 0xe9f9, "copy": 0xe8c8, "open": 0xe8a7, "pane": 0xe90d,
            "star-filled": 0xe735, "prohibited": 0xe733,
            "network": 0xec27, "media": 0xe767, "development": 0xe943, "databases": 0xee94, "desktop": 0xe7f4, "system": 0xe770, "other": 0xe71d,
            "computer": 0xe977, "everybody": 0xe774, "running": 0xec61, "failed": 0xeb90, "warning": 0xe7ba
        })[name] ?? 0

    color: ui?.text ?? "white"
    code: root.usual
    picture: Qt.resolvedUrl(`icons/${root.name}.svg`)
}
