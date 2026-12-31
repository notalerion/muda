// SPDX-License-Identifier: GPL-3.0-or-later
// The program of the day: its picture large, few words
import QtQuick
import Quickshell
import "parts" as Parts

Rectangle {
    id: root

    property var model: null
    property var look: null
    readonly property var hero: model.hero
    readonly property var app: model.appById[hero?.id ?? ""] ?? null
    readonly property bool wide: width > 620
    // The strongest colour of the picture, brought to a fixed lightness so that words stay readable; a grey picture leaves the one of the style
    readonly property color found: Array.from(quantizer.colors).reduce((best, c) => c.hslSaturation * (1 - Math.abs(2 * c.hslLightness - 1)) > best.hslSaturation * (1 - Math.abs(2 * best.hslLightness - 1)) ? c : best, Qt.rgba(0, 0, 0, 1))
    readonly property bool tinted: found.hslHue >= 0 && found.hslSaturation * (1 - Math.abs(2 * found.hslLightness - 1)) > 0.12
    readonly property color back: tinted ? Qt.hsla(found.hslHue, Math.min(0.5, Math.max(0.3, found.hslSaturation)), look.dark ? 0.2 : 0.87, 1) : look.tone("primaryContainer", "#064b6f", "#cae6ff")
    readonly property color ink: tinted ? Qt.hsla(found.hslHue, 0.6, look.dark ? 0.93 : 0.12, 1) : look.tone("onPrimaryContainer", "#cae6ff", "#001e30")

    height: wide ? 300 : 340
    radius: 28
    color: Qt.tint(back, Qt.alpha(ink, mouse.containsMouse ? 0.05 : 0))

    Behavior on color {
        ColorAnimation {
            duration: root.look.time(300)
        }
    }

    ColorQuantizer {
        id: quantizer

        source: shot.shown
        depth: 3
        rescaleSize: 64
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.model.visit("app", root.app.id)
    }

    Picture {
        id: shot

        x: root.wide ? parent.width - width - 16 : 16
        y: 16
        width: root.wide ? Math.round(parent.width * 0.56) : parent.width - 32
        height: root.wide ? parent.height - 32 : 170
        look: root.look
        icon: false
        instead: root.app?.icon ?? ""
        fill: true
        model: root.model
        shotOf: root.hero?.picture?.key ?? ""
        shotIndex: root.hero?.picture?.index ?? 0
        shotSize: "large"
    }

    Column {
        id: words

        x: 28
        y: root.wide ? Math.round((parent.height - height - get.height - 18) / 2) : 200
        width: (root.wide ? shot.x : parent.width) - x - 24
        spacing: root.wide ? 12 : 4

        Picture {
            visible: root.wide
            width: 64
            height: 64
            look: root.look
            source: root.app?.icon ?? ""
            letter: root.app?.name ?? ""
        }

        Parts.Words {
            width: parent.width
            look: root.look
            color: root.ink
            strong: true
            font.pixelSize: root.wide ? 30 : 24
            wrapMode: Text.Wrap
            maximumLineCount: root.wide ? 2 : 1
            text: root.app?.name ?? ""
            Accessible.role: Accessible.Heading
        }

        Parts.Words {
            width: parent.width - (root.wide ? 0 : get.width + 12)
            look: root.look
            color: root.ink
            opacity: 0.85
            font.pixelSize: 15
            wrapMode: Text.Wrap
            maximumLineCount: root.wide ? 3 : 2
            text: root.hero?.line || root.app?.summary || ""
        }
    }

    Get {
        id: get

        // Beside the words in a narrow window, below them in a wide one
        x: root.wide ? words.x : parent.width - width - 20
        y: root.wide ? words.y + words.height + 18 : parent.height - height - 20
        big: root.wide
        model: root.model
        look: root.look
        ident: root.app?.id ?? ""
    }
}
