// SPDX-License-Identifier: GPL-3.0-or-later
// Text. `sub` for what matters less, `strong` for what matters more
import QtQuick

Text {
    property bool sub: false
    property bool strong: false
    property bool title: false

    textFormat: Text.PlainText
    renderType: Kit.look.zoomed ? Text.QtRendering : Text.NativeRendering
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
    color: sub ? Kit.look.sub : Kit.look.fg
    font.family: Kit.look.font
    font.pixelSize: title ? (Kit.look.capitals ? 11 : 14) : Kit.look.px
    font.weight: strong || title ? Kit.look.strong : Font.Normal
    font.capitalization: title && Kit.look.capitals ? Font.AllUppercase : Font.MixedCase
    font.letterSpacing: title && Kit.look.capitals ? 1 : 0
}
