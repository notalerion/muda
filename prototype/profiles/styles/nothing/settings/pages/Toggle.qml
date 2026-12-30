// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

ToggleRow {
    id: root

    property string title: ""
    property string sub: ""
    property bool on: false

    signal moved(on: bool)

    width: root.ownWidth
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
