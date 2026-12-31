// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick

TextInput {
    renderType: Text.NativeRendering
    verticalAlignment: Text.AlignVCenter
    color: Looks.colors.fg
    selectionColor: Looks.colors.selection
    selectedTextColor: Looks.colors.selectionFg

    font {
        hintingPreference: Font.PreferFullHinting
        family: Looks.font.family.ui
        pixelSize: Looks.font.pixelSize.large
        weight: Looks.font.weight.regular
    }

    HoverHandler {
        cursorShape: Qt.IBeamCursor
    }
}
