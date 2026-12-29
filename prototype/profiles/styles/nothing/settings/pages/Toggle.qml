// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// A row with a switch. It shows what the engine did, not what was asked
ToggleRow {
    id: root

    property string title: ""
    property string sub: ""
    property bool on: false

    signal moved(on: bool)

    width: parent?.width ?? 0
    interactive: true
    control: QtObject {
        id: ctl

        property bool checked: root.on
        readonly property bool enabled: root.enabled
        readonly property string text: root.title
        readonly property string subtext: root.sub

        function toggled(): void {
            const wanted = ctl.checked;
            ctl.checked = Qt.binding(() => root.on);
            root.moved(wanted);
        }
    }
}
