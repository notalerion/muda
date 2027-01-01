// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/{Toggle,Pick}.qml, component Act of Prefs.qml (GPL-3.0)
import QtQuick
import ".."

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})
    property var strings: ({})

    property real pillWidth: 170
    property string note: ""
    property bool noteBad: false
    property bool usable: true
    property bool over: false
    property bool down: false
    property bool focused: false
    property bool lit: false

    readonly property color s1: root.kit.plate
    readonly property color s2: root.kit.tile
    readonly property color s3: root.kit.trackBg
    readonly property color mute: root.kit.quiet
    readonly property color grey: root.kit.subfg
    readonly property color fg: root.kit.fg
    readonly property color ink: root.kit.ink
    readonly property color accent: root.kit.accent
    readonly property color danger: root.kit.danger
    readonly property string sans: root.kit.fontFamily

    readonly property real room: root.control?.parent?.width ?? root.parent?.width ?? root.pillWidth
    readonly property real gap: 12
    readonly property real ownWidth: root.note === "" ? Math.min(root.room, root.pillWidth + root.gap) : root.room
    readonly property real noteRoom: root.width - pill.width - 24
    readonly property bool noteBeside: root.noteRoom >= Math.min(300, words.implicitWidth)

    readonly property alias pill: pill
    default property alias inside: pill.data

    readonly property real cell: probe.implicitWidth / probe.text.length

    function span(text: string): real {
        const firstWideLetter = 0x1100;
        const cells = Array.from(text.toUpperCase()).reduce((sum, c) => sum + (c.codePointAt(0) < firstWideLetter ? 1 : 2), 0);
        return Math.ceil(cells * root.cell) + 4;
    }

    function iconOf(name: string): string {
        return name === "" ? "" : String(root.kit.icon(name) ?? name);
    }

    implicitWidth: root.pillWidth
    implicitHeight: (root.note === "" ? pill.height : root.noteBeside ? Math.max(pill.height, words.height) : pill.height + 8 + words.height) + root.gap
    opacity: root.usable ? 1 : 0.42

    GlyphLabel {
        id: probe

        visible: false
        text: "MMMMMMMMMM"
    }

    Rectangle {
        id: pill

        width: Math.min(root.width, root.pillWidth)
        height: 64
        radius: 32
        color: !root.usable ? root.s2 : root.down ? root.mute : root.over ? root.s3 : root.s2
        border.width: root.focused ? 2 : 0
        border.color: root.fg

        Behavior on color {
            ColorAnimation {
                duration: Motion.fade
            }
        }
    }

    Text {
        id: words

        x: root.noteBeside ? pill.width + 24 : 28
        y: root.noteBeside ? Math.max(0, (pill.height - height) / 2) : pill.height + 8
        width: root.noteBeside ? root.noteRoom : root.width - 28
        visible: root.note !== ""
        text: root.note
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: root.noteBad ? root.danger : root.grey
        font.family: root.sans
        font.pixelSize: root.kit.text(13)
    }
}
