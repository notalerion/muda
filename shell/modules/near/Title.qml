// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import qs.modules.look

LookText {
    font.family: Look.titleFont
    font.pixelSize: Look.nothing ? 30 : 24
    font.weight: Look.windows ? Font.DemiBold : Look.nothing ? Font.Black : Font.Medium
    elide: Text.ElideRight
    maximumLineCount: 1
}
