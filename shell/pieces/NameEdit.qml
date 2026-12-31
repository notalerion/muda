// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/taskView, where each style had its own
// A name is written anew in its place: Enter or a click elsewhere keeps it, Escape does not.
import QtQuick

TextInput {
    id: root

    property bool editing: false

    signal renamed(name: string)

    function edit(name: string): void {
        root.text = name;
        root.editing = true;
        root.selectAll();
        root.forceActiveFocus();
    }

    function keep(): void {
        if (!root.editing)
            return;
        root.editing = false;
        root.renamed(root.text);
    }

    visible: root.editing
    clip: true
    maximumLength: 50
    Keys.onEscapePressed: root.editing = false
    onAccepted: root.keep()
    onActiveFocusChanged: {
        if (!root.activeFocus)
            root.keep();
    }
}
