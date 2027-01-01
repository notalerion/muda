// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the small key of shell/modules/screenkeys/Board.qml, which is a window of Quickshell. The sign that opens the board.
import QtQuick

Rectangle {
    id: root

    required property var login

    function used(): void {
        root.login.boardOpen = true;
    }

    width: 48
    height: 48
    activeFocusOnTab: true
    radius: Math.min(root.login.boardLook.corner, height / 2)
    color: root.login.boardLook.ground
    border.width: root.activeFocus ? 2 : 0
    border.color: root.login.boardLook.ink
    Accessible.role: Accessible.Button
    Accessible.name: root.login.tr("Keyboard on the screen")
    Accessible.onPressAction: root.used()
    Keys.onReturnPressed: root.used()
    Keys.onEnterPressed: root.used()
    Keys.onSpacePressed: root.used()

    Sign {
        id: sign

        anchors.centerIn: parent
        picture: "keyboard"
        ink: root.login.boardLook.ink
        width: Math.round(root.height / 2)
    }
    TapHandler {
        gesturePolicy: TapHandler.WithinBounds
        onTapped: root.used()
    }
}
