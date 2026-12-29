// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick

Text {
    renderType: Text.NativeRendering
    // Titles come from other programs; never guess markup in them
    textFormat: Text.PlainText
    verticalAlignment: Text.AlignVCenter
    color: Looks.colors.fg
    linkColor: Looks.colors.link

    font {
        hintingPreference: Font.PreferDefaultHinting
        family: Looks.font.family.ui
        pixelSize: Looks.font.pixelSize.normal
        weight: Looks.font.weight.regular
        variableAxes: Looks.font.variableAxes.ui
    }
}
