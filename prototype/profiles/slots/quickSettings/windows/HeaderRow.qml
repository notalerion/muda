// Adapted from end-4/dots-hyprland (waffle/actionCenter/HeaderRow.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

RowLayout {
    id: root

    required property string title

    signal backRequested()

    spacing: 4

    WPanelIconButton {
        genuine: true
        iconSize: 14
        iconName: "arrow-left"
        onClicked: root.backRequested()
    }

    WText {
        Layout.fillWidth: true
        elide: Text.ElideRight
        text: root.title
        font.pixelSize: Looks.font.pixelSize.large
    }
}
