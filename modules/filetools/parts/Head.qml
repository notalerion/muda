// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Word {
    soft: !Style.borders
    font.family: Style.labelFont
    font.pixelSize: Style.dots ? 11 : Style.shape.text
    font.weight: Style.borders ? Font.DemiBold : Font.Normal
    font.capitalization: Style.dots ? Font.AllUppercase : Font.MixedCase
    font.letterSpacing: Style.dots ? 1.4 : 0
}
