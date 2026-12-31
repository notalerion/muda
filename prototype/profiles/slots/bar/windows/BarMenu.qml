// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/BarMenu.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick

BarPopup {
    id: root

    property var model: []
    property var handle: null
    property int minimumWidth: 168

    padding: 1 // the border

    contentComponent: Component {
        MenuPanel {
            active: root.active
            model: root.model
            handle: root.handle
            minimumWidth: root.minimumWidth
            x: 1
            y: 1
            width: implicitWidth
            height: implicitHeight
            onDone: {
                const flyout = root.nested ? OpenPopup.current : null;
                root.close();
                Qt.callLater(() => flyout?.close());
            }
        }
    }
}
