// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls

Button {
    id: root

    implicitHeight: 32
    implicitWidth: 32
    property alias radius: closeButtonBg.radius
    property alias topRightRadius: closeButtonBg.topRightRadius

    background: Rectangle {
        id: closeButtonBg

        z: 1
        opacity: root.hovered ? 1 : 0
        color: root.pressed ? Looks.colors.dangerActive : Looks.colors.danger

        Behavior on opacity {
            Fade {}
        }
        Behavior on color {
            ColorFade {}
        }
    }

    // The button stretches its content, so the glyph sits in an item of its own; 10 of its 16 px are drawn
    contentItem: Item {
        FluentIcon {
            anchors.centerIn: parent
            icon: "caption-close"
            implicitSize: 16
            color: root.hovered ? "#FFFFFF" : Looks.colors.fg
        }
    }
}
