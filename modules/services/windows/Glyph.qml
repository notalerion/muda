// SPDX-License-Identifier: GPL-3.0-or-later
// One-colour glyph: the owner's own Segoe Fluent Icons when `open` found it, else the free Fluent icon in icons/
import QtQuick
import QtQuick.Effects

Item {
    id: root

    property var ui: null
    property string name: ""
    property int size: 16
    property color color: ui?.text ?? "white"
    readonly property int code: ({
            "menu": 0xe700, "search": 0xe721, "more": 0xe712, "check": 0xe73e, "dismiss": 0xe711, "back": 0xe72b, "down": 0xe74b,
            "chevron-right": 0xe76c, "chevron-down": 0xe70d, "chevron-up": 0xe70e, "play": 0xe768, "stop": 0xe71a, "restart": 0xe777,
            "services": 0xea86, "ports": 0xe839, "log": 0xe9f9, "copy": 0xe8c8, "open": 0xe8a7, "pane": 0xe90d,
            "star-filled": 0xe735, "prohibited": 0xe733,
            "network": 0xec27, "media": 0xe767, "development": 0xe943, "databases": 0xee94, "desktop": 0xe7f4, "system": 0xe770, "other": 0xe71d,
            "computer": 0xe977, "everybody": 0xe774, "running": 0xec61, "failed": 0xeb90, "warning": 0xe7ba,
            "caption-minimize": 0xe921, "caption-maximize": 0xe922, "caption-restore": 0xe923, "caption-close": 0xe8bb
        })[name] ?? 0
    readonly property bool genuine: (ui?.iconFont ?? "") !== "" && code > 0

    width: size
    height: size

    Text {
        anchors.centerIn: parent
        visible: root.genuine
        renderType: Text.NativeRendering
        color: root.color
        font.family: root.ui?.iconFont ?? ""
        font.pixelSize: root.size
        text: root.genuine ? String.fromCodePoint(root.code) : ""
    }

    Loader {
        anchors.fill: parent
        active: !root.genuine && root.name !== ""

        sourceComponent: Item {
            Image {
                id: picture

                anchors.fill: parent
                source: Qt.resolvedUrl(`icons/${root.name}.svg`)
                sourceSize: Qt.size(root.size * Screen.devicePixelRatio, root.size * Screen.devicePixelRatio)
                visible: false
            }

            MultiEffect {
                anchors.fill: picture
                source: picture
                brightness: 1
                colorization: 1
                colorizationColor: root.color
            }
        }
    }
}
