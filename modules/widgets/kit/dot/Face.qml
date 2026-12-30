// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/Theme.qml
// Letters and greys of glyph-rice for the free widgets of dots; the colours are those of the style that is on
pragma Singleton

import QtQuick
import ".."

QtObject {
    id: root

    readonly property var look: Kit.look
    readonly property color fg: root.look.fg
    readonly property color grey: root.look.sub
    readonly property color s1: root.look.card
    readonly property color s2: root.look.tile
    readonly property color s3: root.look.line
    readonly property color red: root.look.bad
    readonly property int t: root.look.moving

    readonly property string dot: root.dotFile.name
    readonly property string ui: root.uiFile.name
    readonly property string mono: root.monoFile.name
    readonly property string signs: root.signsFile.name

    readonly property FontLoader dotFile: FontLoader {
        source: Qt.resolvedUrl("../fonts/Doto.ttf")
    }
    readonly property FontLoader uiFile: FontLoader {
        source: Qt.resolvedUrl("../fonts/SpaceGrotesk-Regular.otf")
    }
    readonly property FontLoader uiLightFile: FontLoader {
        source: Qt.resolvedUrl("../fonts/SpaceGrotesk-Light.otf")
    }
    readonly property FontLoader uiStrongFile: FontLoader {
        source: Qt.resolvedUrl("../fonts/SpaceGrotesk-SemiBold.otf")
    }
    readonly property FontLoader monoFile: FontLoader {
        source: Qt.resolvedUrl("../fonts/SpaceMono-Regular.ttf")
    }
    readonly property FontLoader signsFile: FontLoader {
        source: Qt.resolvedUrl("../fonts/DotSigns.ttf")
    }
}
