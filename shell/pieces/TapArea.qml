// SPDX-License-Identifier: GPL-3.0-or-later
// From: settings/pages/Tap.qml of windows and nothing, where each had its own
import QtQuick

// What can be pressed: with the mouse, or with Tab and then Space or Enter. A ring shows where the keyboard is.
// `clicked` has no event when it came from the keyboard
MouseArea {
    id: root

    // A slider has the arrows instead
    property bool presses: true
    // One of a list: the arrows go to the next and the one before
    property bool listed: false
    // How far outside the ring is, and how round. Bare words have no edge of their own
    property real out: root.parent instanceof Text ? 4 : 0
    property real ringRadius: root.parent?.radius ?? 4

    hoverEnabled: true
    activeFocusOnTab: root.enabled

    onPressed: {
        // The mouse leaves no ring behind
        const at = Window.activeFocusItem;
        if (at && !(at instanceof TextInput))
            at.focus = false;
    }

    Keys.onPressed: event => {
        if (root.presses && [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) {
            event.accepted = true;
            if (root.enabled && !event.isAutoRepeat)
                root.clicked(null);
        } else if (root.listed && (event.key === Qt.Key_Up || event.key === Qt.Key_Down)) {
            event.accepted = true;
            root.nextItemInFocusChain(event.key === Qt.Key_Down)?.forceActiveFocus(Qt.TabFocusReason);
        }
    }

    Loader {
        anchors.fill: parent
        anchors.margins: -root.out
        active: root.activeFocus

        sourceComponent: Rectangle {
            readonly property var kit: {
                let up = root.parent;
                while (up && !up.kit && !up.page?.kit)
                    up = up.parent;
                return up?.kit ?? up?.page?.kit ?? null;
            }

            color: "transparent"
            radius: root.ringRadius + root.out
            border.width: kit?.ringWidth ?? 2
            border.color: kit?.fg ?? "transparent"
        }
    }
}
