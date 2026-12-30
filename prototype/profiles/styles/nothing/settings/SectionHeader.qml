// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Prefs.qml, the caption of a page (GPL-3.0)
import QtQuick
import ".."

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})
    property string text: ""

    readonly property string headingText: root.control ? String(root.control.text ?? "") : root.text

    implicitWidth: label.implicitWidth
    implicitHeight: root.headingText === "" ? 0 : label.implicitHeight + 16

    GlyphLabel {
        id: label

        width: parent.width
        text: root.headingText
        elide: Text.ElideRight
        color: root.kit?.subfg ?? "#8c8c8c"
    }
}
