// SPDX-License-Identifier: GPL-3.0-only
import QtQuick

Rectangle {
    property color bgColor: "#202020"
    property color borderColor: "#3d3d3d"
    property int cornerRadius: 8

    color: bgColor
    radius: cornerRadius
    border {
        width: 1
        color: borderColor
    }
}
