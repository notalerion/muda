// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick

Column {
    id: root

    property bool showArrows: true
    property int currentIndex: 0
    property int count: 1
    signal clicked(int index)
    signal increasePage()
    signal decreasePage()

    visible: root.count > 1
    spacing: 6

    NavigationArrow {
        visible: root.showArrows
        down: false
    }

    Repeater {
        model: root.count

        delegate: MouseArea {
            id: pageIndicator

            required property int index

            hoverEnabled: true
            onClicked: root.clicked(pageIndicator.index)
            anchors.horizontalCenter: parent.horizontalCenter
            implicitWidth: 6
            implicitHeight: 6

            Circle {
                anchors.centerIn: parent
                diameter: (pageIndicator.index === root.currentIndex || pageIndicator.containsMouse) && !pageIndicator.pressed ? 6 : 4
                color: pageIndicator.containsMouse ? Looks.colors.controlBgHover : Looks.colors.controlBg
            }
        }
    }

    NavigationArrow {
        visible: root.showArrows
        down: true
    }

    component NavigationArrow: FluentIcon {
        id: navArrow

        required property bool down

        anchors.horizontalCenter: parent.horizontalCenter
        implicitHeight: 12
        implicitWidth: 12 - (upArea.containsPress ? 2 : 0)
        icon: navArrow.down ? "caret-down" : "caret-up"
        color: upArea.containsMouse ? Looks.colors.controlBgHover : Looks.colors.controlBg
        filled: true
        opacity: ((navArrow.down && root.currentIndex < root.count - 1) || (!navArrow.down && root.currentIndex > 0)) ? 1 : 0

        MouseArea {
            id: upArea

            anchors.fill: parent
            hoverEnabled: true
            onClicked: navArrow.down ? root.increasePage() : root.decreasePage()
        }
    }
}
