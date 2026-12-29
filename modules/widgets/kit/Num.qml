// SPDX-License-Identifier: GPL-3.0-or-later
// A large number: a time, a temperature
import QtQuick

Text {
    property int px: 32

    textFormat: Text.PlainText
    color: Kit.look.fg
    font.family: Kit.look.numbers
    font.pixelSize: px
    font.weight: Kit.look.numberWeight
    font.features: ({ "tnum": 1 })
}
