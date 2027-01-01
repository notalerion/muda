// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Caelestia.Scheme

// Shows where the keyboard is
Rectangle {
    // What has the corners, and how far outside of it the ring is
    required property Rectangle around
    property real out

    color: "transparent"
    border.width: Colours.contrast ? 4 : 2
    border.color: Colours.palette.onSurface
    topLeftRadius: around.topLeftRadius + out
    topRightRadius: around.topRightRadius + out
    bottomLeftRadius: around.bottomLeftRadius + out
    bottomRightRadius: around.bottomRightRadius + out
}
