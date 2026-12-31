// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// Finds in the list below it: with a word in it, Enter goes to the first line found
LookField {
    id: root

    readonly property string word: root.text.trim().toLowerCase()

    icon: "search"
    keepsEnter: root.text !== ""
    onAccepted: {
        if (root.text !== "")
            root.input.nextItemInFocusChain().forceActiveFocus(Qt.TabFocusReason);
    }
}
