// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import qs.modules.look

LookText {
    soft: !Look.windows
    font.family: Look.smallFont
    font.pixelSize: Look.nothing ? 11 : 13
    font.capitalization: Look.nothing ? Font.AllUppercase : Font.MixedCase
    font.letterSpacing: Look.nothing ? 1 : 0
    font.weight: Look.windows ? Font.DemiBold : Font.Normal
}
