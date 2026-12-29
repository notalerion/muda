// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls

TextField {
    id: root

    clip: true
    renderType: Text.NativeRendering
    verticalAlignment: Text.AlignVCenter
    color: Looks.colors.fg
    placeholderTextColor: Looks.colors.subfg
    selectionColor: Looks.colors.selection
    selectedTextColor: Looks.colors.selectionFg
    leftPadding: 10
    rightPadding: 10
    topPadding: 6
    bottomPadding: 6

    font {
        hintingPreference: Font.PreferDefaultHinting
        family: Looks.font.family.ui
        pixelSize: Looks.font.pixelSize.normal
        weight: Looks.font.weight.regular
    }

    background: Rectangle {
        implicitHeight: 32
        radius: Looks.radius.medium
        color: Looks.colors.inputBg
        border.width: 1
        border.color: root.activeFocus ? Looks.colors.accent : Looks.colors.bg2Border

        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            height: root.activeFocus ? 2 : 1
            radius: 1
            color: root.activeFocus ? Looks.colors.accent : Looks.colors.controlBg
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: true
        cursorShape: Qt.IBeamCursor
    }
}
