// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import ".."

ToggleRow {
    id: root

    property var page: null
    property string icon: ""
    property string title: ""
    property string sub: ""
    property bool on: false

    signal moved(on: bool)

    width: root.page?.width ?? 0
    drawCard: true
    interactive: true
    kit: root.page?.kit ?? null
    iconName: root.icon !== "" && root.kit ? root.kit.icon(root.icon) : ""
    strings: ({
            on: root.page?.tr("On") ?? "",
            off: root.page?.tr("Off") ?? ""
        })
    control: QtObject {
        id: ctl

        property bool checked: root.on
        readonly property bool enabled: root.enabled
        readonly property string text: root.title
        readonly property string subtext: root.sub

        // The row writes the new value; the engine decides, and the binding shows what it did
        function toggled(): void {
            const wanted = ctl.checked;
            ctl.checked = Qt.binding(() => root.on);
            root.moved(wanted);
        }
    }
}
