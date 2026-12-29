// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/BarMenu.qml), GPL-3.0.
pragma ComponentBehavior: Bound

BarPopup {
    id: root

    property alias model: panel.model
    property alias handle: panel.handle
    property alias minimumWidth: panel.minimumWidth

    padding: 1 // the border

    onActiveChanged: panel.current = -1

    contentItem: MenuPanel {
        id: panel

        active: root.active
        x: 1
        y: 1
        width: implicitWidth
        height: implicitHeight
        onDone: root.close()
    }
}
