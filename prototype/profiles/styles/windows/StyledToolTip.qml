// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls

ToolTip {
    id: root

    property bool extraVisibleCondition: true
    property bool alternativeVisibleCondition: false
    readonly property bool parentHovered: (root.parent as Control)?.hovered ?? false
    readonly property bool internalVisibleCondition: (root.extraVisibleCondition && root.parentHovered) || root.alternativeVisibleCondition

    verticalPadding: 5
    horizontalPadding: 10
    background: null
    delay: 0
    visible: root.internalVisibleCondition

    font {
        family: Looks.font.family.ui
        pixelSize: Looks.font.pixelSize.normal
        hintingPreference: Font.PreferNoHinting
    }

    contentItem: StyledToolTipContent {
        font: root.font
        text: root.text
        shown: root.internalVisibleCondition
        horizontalPadding: root.horizontalPadding
        verticalPadding: root.verticalPadding
    }
}
