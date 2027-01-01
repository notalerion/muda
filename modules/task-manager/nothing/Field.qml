// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../kit" as Kit

Kit.TextBox {
    size: 13
    leftPad: 14
    radius: 16
    color: ui.card
    border.color: input.activeFocus ? ui.text : ui.line
    mark: ui.text
    markInk: ui.base
}
