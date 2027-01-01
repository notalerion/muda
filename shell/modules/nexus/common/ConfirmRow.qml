// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Scheme
import qs.pieces

// A button for what cannot be undone: the first press asks, the second one does it
RowButton {
    id: root

    property string action
    property string question
    // What the question is about: when it changes, the question is asked again
    property alias about: again.about
    property alias sure: again.sure

    signal confirmed

    icon: "delete"
    text: root.sure ? root.question : root.action
    iconLabel.color: Colours.palette.error
    label.color: root.sure ? Colours.palette.error : Colours.palette.onSurface
    onClicked: {
        if (again.press())
            root.confirmed();
    }

    SecondPress {
        id: again
    }
}
