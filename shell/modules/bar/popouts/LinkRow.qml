// SPDX-License-Identifier: GPL-3.0-or-later
// From: Network.qml and Bluetooth.qml beside this, where it stood three times
// A network, a card or a device: what is in it, and at the end the round button that connects or lets go
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.components.controls

RowLayout {
    id: root

    default property alias parts: parts.data
    property bool on: false
    property bool busy: false
    property bool disabled: false

    signal pressed

    Layout.fillWidth: true
    Layout.rightMargin: Tokens.padding.extraSmall
    spacing: Tokens.spacing.small

    opacity: 0
    scale: 0.7

    Component.onCompleted: {
        opacity = 1;
        scale = 1;
    }

    Behavior on opacity {
        Anim {
            type: Anim.DefaultEffects
        }
    }

    Behavior on scale {
        Anim {}
    }

    RowLayout {
        id: parts

        Layout.fillWidth: true
        spacing: root.spacing
    }

    StyledRect {
        implicitWidth: implicitHeight
        implicitHeight: icon.implicitHeight + Tokens.padding.extraSmall

        radius: Tokens.rounding.full
        color: Qt.alpha(Colours.palette.primary, root.on ? 1 : 0)

        CircularIndicator {
            anchors.fill: parent
            running: root.busy
        }

        StateLayer {
            color: root.on ? Colours.palette.onPrimary : Colours.palette.onSurface
            disabled: root.busy || root.disabled
            onClicked: root.pressed()
        }

        MaterialIcon {
            id: icon

            anchors.centerIn: parent
            animate: true
            text: root.on ? "link_off" : "link"
            color: root.on ? Colours.palette.onPrimary : Colours.palette.onSurface
            opacity: root.busy ? 0 : 1

            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }
    }
}
