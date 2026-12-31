// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/power, where windows and nothing had each their own
// The panel that ends the session, without a look: the choices, which one is chosen, the keys. services.session.offers makes them.
import QtQuick

PanelView {
    id: root

    required property var services
    required property var choices // [{ id, text, run, stays }], stays: the panel stays open
    property bool open: true
    property int index: 0
    property var otherKeys: ({}) // key pressed: key meant
    readonly property var chosen: root.choices[root.index] ?? null

    function step(by: int): void {
        root.index = (root.index + by + root.choices.length) % root.choices.length;
    }

    function take(choice: var): void {
        if (!root.open || !choice)
            return;
        if (!choice.stays)
            root.closeRequested();
        choice.run();
    }

    onOpening: root.index = 0
    onChoicesChanged: root.index = Math.max(0, Math.min(root.index, root.choices.length - 1))

    Keys.onPressed: event => {
        const key = root.otherKeys[event.key] ?? event.key;
        if (key === Qt.Key_Escape)
            root.closeRequested();
        else if (key === Qt.Key_Down || key === Qt.Key_Tab)
            root.step(1);
        else if (key === Qt.Key_Up || key === Qt.Key_Backtab)
            root.step(-1);
        else if (key === Qt.Key_Home || key === Qt.Key_End)
            root.index = key === Qt.Key_Home ? 0 : root.choices.length - 1;
        else if (![Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(key))
            return;
        else if (!event.isAutoRepeat)
            root.take(root.chosen);
        event.accepted = true;
    }
}
