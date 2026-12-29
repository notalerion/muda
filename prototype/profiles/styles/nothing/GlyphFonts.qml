// SPDX-License-Identifier: GPL-3.0-or-later
// Loads bundled SIL OFL 1.1 Glyph fonts (Doto, Space Grotesk, Space Mono) from styles/nothing/fonts/.
// QFontDatabase caches loaded URLs process-wide across instances.
pragma ComponentBehavior: Bound

import QtQuick

QtObject {
    id: root

    Component.onCompleted: GlyphFontStore.retain()
    Component.onDestruction: GlyphFontStore.release()

    readonly property string dot: GlyphFontStore.dot
    readonly property string ui: GlyphFontStore.ui
    readonly property string mono: GlyphFontStore.mono
}
