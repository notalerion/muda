// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import qs.pieces
import QtQuick.Layouts
import "pages"

FluentRow {
    id: root

    property real buttonsWidth: 0
    readonly property string trailingKey: root.signOf(root.control?.trailingIcon || (root.control?.plainEnd ? "" : "chevron_right"))

    heading: String(root.control?.text ?? "")
    off: Boolean(root.control?.disabled)
    endMargin: root.buttonsWidth > 0 ? root.buttonsWidth + 32 : 16
    hovered: btnMouse.containsMouse && !root.off
    pressed: btnMouse.pressed && !root.off
    place: [
        SettingsIcon {
            visible: root.trailingKey !== ""
            name: root.trailingKey
            size: 12
            Layout.rightMargin: 2
            color: root.subfgColor
            Layout.alignment: Qt.AlignVCenter
        }
    ]

    TapArea {
        id: btnMouse

        anchors.fill: parent
        enabled: !root.off
        onClicked: mouse => {
            if (root.control && typeof root.control.clicked === "function")
                root.control.clicked(mouse);
        }
    }
}
