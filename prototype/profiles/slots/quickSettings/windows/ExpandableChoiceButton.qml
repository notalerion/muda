// Adapted from end-4/dots-hyprland (waffle/actionCenter/ExpandableChoiceButton.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

WChoiceButton {
    id: root

    property bool expanded: false
    property var list: null

    checked: root.expanded
    clip: true
    horizontalPadding: 12
    verticalPadding: 6
    animateChoiceHighlight: false

    Behavior on implicitHeight {
        Move {}
    }

    onExpandedChanged: {
        if (root.expanded)
            root.list?.closeOthers(root);
    }
    onClicked: root.expanded = !root.expanded
}
