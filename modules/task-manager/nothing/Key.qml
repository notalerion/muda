// SPDX-License-Identifier: GPL-3.0-or-later
// The pill button of the style, also for the keyboard and screen readers
import QtQuick

Pill {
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
    Keys.onSpacePressed: event => event.isAutoRepeat || use()
    Keys.onReturnPressed: event => event.isAutoRepeat || use()
    Keys.onEnterPressed: event => event.isAutoRepeat || use()
}
