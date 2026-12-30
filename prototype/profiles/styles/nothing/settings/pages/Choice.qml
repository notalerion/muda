// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import ".."

SelectRow {
    id: root

    property string title: ""
    property string sub: ""
    property var choices: []
    property var value: null
    property string otherText: ""

    signal picked(value: var)

    width: root.ownWidth
    z: root.expanded ? 10 : 0
    control: QtObject {
        readonly property bool enabled: root.enabled
        readonly property string label: root.title
        readonly property string subtext: root.sub
        readonly property var menuItems: root.choices
        readonly property var active: root.choices.find(c => c.value === root.value) ?? null
        readonly property string fallbackText: root.otherText

        function selected(item: var): void {
            root.picked(item.value);
        }
    }
}
