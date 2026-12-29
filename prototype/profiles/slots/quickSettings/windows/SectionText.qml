// Adapted from end-4/dots-hyprland (waffle/actionCenter/SectionText.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

WText {
    Layout.leftMargin: 12
    Layout.rightMargin: 12
    Layout.topMargin: 6
    Layout.bottomMargin: 6

    font {
        weight: Looks.font.weight.stronger
        pixelSize: Looks.font.pixelSize.large
    }
}
