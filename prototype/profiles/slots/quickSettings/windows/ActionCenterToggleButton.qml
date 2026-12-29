// Adapted from end-4/dots-hyprland (waffle/actionCenter/toggles/ActionCenterToggleButton.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

ColumnLayout {
    id: root

    required property QuickToggleModel toggleModel
    required property string icon
    property string name: root.toggleModel?.name ?? ""
    property bool available: root.toggleModel?.available ?? true
    property bool toggled: root.toggleModel?.toggled ?? false
    property var mainAction: root.toggleModel?.mainAction ?? null
    property bool hasMenu: (root.toggleModel?.hasMenu ?? false) && root.menu !== null
    property Component menu: null
    // Accessibility and Project: one button that only opens its list
    property bool menuOnly: false

    signal openMenuRequested(pageComp: Component)

    property color colBackground: root.toggled ? Looks.colors.accent : Looks.colors.bg2
    property color colBorder: root.toggled ? Looks.colors.accentHover : Looks.colors.bg2Border
    property color colForeground: root.toggled ? Looks.colors.accentFg : Looks.colors.fg
    property real wholeToggleWidth: 96

    spacing: 0

    AcrylicRectangle {
        Layout.fillWidth: true
        implicitWidth: root.wholeToggleWidth
        implicitHeight: 48
        color: root.colBackground
        radius: Looks.radius.medium

        RowLayout {
            anchors.fill: parent
            spacing: 0

            ToggleFragment {
                topLeftRadius: Looks.radius.medium
                bottomLeftRadius: Looks.radius.medium
                topRightRadius: root.hasMenu && !root.menuOnly ? 0 : Looks.radius.medium
                bottomRightRadius: root.hasMenu && !root.menuOnly ? 0 : Looks.radius.medium
                withChevron: root.menuOnly
                iconName: root.icon
                enabled: root.available
                opacity: root.available ? 1 : 0.4
                Accessible.name: root.name
                onClicked: {
                    if (root.menuOnly)
                        root.openMenuRequested(root.menu);
                    else if (root.mainAction)
                        root.mainAction();
                }
            }

            FadeLoader {
                Layout.fillHeight: true
                Layout.fillWidth: true
                shown: root.hasMenu && !root.menuOnly
                sourceComponent: ToggleFragment {
                    topLeftRadius: 0
                    bottomLeftRadius: 0
                    topRightRadius: Looks.radius.medium
                    bottomRightRadius: Looks.radius.medium
                    iconName: "chevron-right"
                    onClicked: {
                        if (root.menu)
                            root.openMenuRequested(root.menu);
                    }
                }
            }
        }
    }

    Item {
        implicitWidth: root.wholeToggleWidth
        implicitHeight: 32

        WText {
            anchors {
                verticalCenter: parent.verticalCenter
                left: parent.left
                right: parent.right
            }
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: root.name
        }
    }

    component ToggleFragment: WButton {
        id: toggleFragment

        required property string iconName
        property bool withChevron: false

        Layout.fillHeight: true
        Layout.fillWidth: true
        inset: 0
        backgroundOpacity: 0.8
        checked: root.toggled
        border.width: 1
        border.color: root.colBorder

        contentItem: Item {
            Row {
                anchors.centerIn: parent
                spacing: 6

                FluentIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    genuine: true
                    icon: toggleFragment.iconName
                    implicitSize: 16
                    color: root.colForeground
                }

                FluentIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: toggleFragment.withChevron
                    genuine: true
                    icon: "chevron-right"
                    implicitSize: 12
                    color: root.colForeground
                }
            }
        }
    }
}
