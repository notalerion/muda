// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import ".."

// A card that leads somewhere: icon, title, one line, arrow
RowButton {
    id: root

    property var page: null
    property string icon: ""
    property string title: ""
    property string sub: ""
    // Opens a program instead of a page
    property bool external: false
    // Off for a card with a button at the right
    property bool arrow: true

    signal opened

    width: root.page?.width ?? 0
    drawCard: true
    kit: root.page.kit
    control: QtObject {
        readonly property string text: root.title
        readonly property string subtext: root.sub
        readonly property string icon: root.icon
        readonly property string trailingIcon: !root.arrow ? "" : root.external ? "open_in_new" : "chevron_right"
        readonly property bool plainEnd: !root.arrow
        readonly property bool disabled: !root.enabled

        function clicked(mouse: var): void {
            root.opened();
        }
    }
}
