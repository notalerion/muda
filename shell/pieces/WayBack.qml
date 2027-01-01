// SPDX-License-Identifier: GPL-3.0-or-later
// From: modules/store/windows/Face.qml, which had the side button alone
// New: looked at MouseArea and Shortcut of Qt; no piece of Quickshell or Caelestia goes back
// The way back of a window: the side button of the mouse, Alt+Left, and Backspace where nobody is writing.
// It lies over the content and takes only that button. What is written in `form` is not thrown away by it
import QtQuick

MouseArea {
    id: root

    property bool can: false
    property Item form: null

    signal back

    function isWritten(item: Item): bool {
        if (!item.visible)
            return false;
        if (item instanceof TextInput || item instanceof TextEdit)
            return !item.readOnly && item.text !== "";
        return Array.from(item.children).some(child => root.isWritten(child));
    }

    function go(): void {
        if (root.can && !(root.form && root.isWritten(root.form)))
            root.back();
    }

    anchors.fill: parent
    z: 1000
    enabled: root.can
    acceptedButtons: Qt.BackButton
    onClicked: root.go()

    Shortcut {
        enabled: root.can
        autoRepeat: false
        sequences: ["Alt+Left", "Back", "Backspace"]
        onActivated: root.go()
    }
}
