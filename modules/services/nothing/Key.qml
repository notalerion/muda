// SPDX-License-Identifier: GPL-3.0-or-later
// The pill button of the style, also for the keyboard and screen readers
import QtQuick
import "parts" as Parts

Parts.Pill {
    id: root

    property string about: ""

    function use(): void {
        if (root.enabled)
            root.clicked();
    }

    activeFocusOnTab: enabled
    border.width: activeFocus ? 2 : current || alarm ? 0 : 1
    border.color: activeFocus ? ui.dim : ui.line
    Accessible.role: Accessible.Button
    Accessible.name: about || text
    Accessible.checked: current
    Accessible.onPressAction: use()
    Keys.onSpacePressed: use()
    Keys.onReturnPressed: use()
    Keys.onEnterPressed: use()
}
