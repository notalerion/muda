// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/startMenu/startPage/StartAppButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

WButton {
    id: root

    required property var appEntry
    required property var services
    required property var bus
    required property string screenName
    required property StartPins pins
    // A line of the list: picture and name side by side
    property bool inRow: false

    readonly property string appId: String(root.appEntry?.id ?? "")
    readonly property string appName: String(root.appEntry?.displayName ?? Looks.appName(root.appId, String(root.appEntry?.name ?? "")))
    readonly property string appIcon: String(root.appEntry?.iconSource ?? (root.services.apps.iconFor(root.appId) || root.appEntry?.icon || root.appId))
    readonly property bool pinnedStart: root.pins.has(root.appId)
    readonly property bool pinnedTaskbar: root.pins.isBarPinned(root.appId)
    readonly property bool menuOpen: Boolean((menuLoader.item as WMenu)?.visible)

    implicitWidth: 96
    implicitHeight: root.inRow ? 40 : 84
    horizontalPadding: root.inRow ? 10 : 4
    verticalPadding: 4

    onAppIdChanged: {
        if (menuLoader.active)
            (menuLoader.item as WMenu)?.close();
    }

    onClicked: {
        root.services.apps.launch(root.appId);
        root.bus.close("launcher", root.screenName);
    }

    altAction: () => {
        menuLoader.active = true;
        (menuLoader.item as WMenu)?.popup();
    }

    contentItem: GridLayout {
        columns: root.inRow ? 2 : 1
        rowSpacing: 5
        columnSpacing: 16

        Item {
            Layout.topMargin: root.inRow ? 0 : 6
            Layout.alignment: root.inRow ? Qt.AlignVCenter : Qt.AlignHCenter
            implicitWidth: root.inRow ? 24 : 32
            implicitHeight: implicitWidth

            WAppIcon {
                id: tileIcon

                anchors.centerIn: parent
                iconName: root.appIcon
                implicitSize: parent.implicitWidth
                tryCustomIcon: false
            }

            Loader {
                anchors.fill: parent
                active: tileIcon.source.toString() === ""

                sourceComponent: Rectangle {
                    radius: Looks.radius.medium
                    color: Looks.colors.bg2

                    FluentIcon {
                        anchors.centerIn: parent
                        icon: WIcons.guessIconForName(root.appName)
                        implicitSize: 20
                        color: Looks.colors.accent
                    }
                }
            }
        }

        WText {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.rightMargin: 4
            text: root.appName
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            maximumLineCount: root.inRow ? 1 : 2
            lineHeight: 16
            lineHeightMode: Text.FixedHeight
            horizontalAlignment: root.inRow ? Text.AlignLeft : Text.AlignHCenter
            verticalAlignment: root.inRow ? Text.AlignVCenter : Text.AlignTop
        }
    }

    Loader {
        active: root.shouldShowTooltip && !root.menuOpen

        sourceComponent: WToolTip {
            text: root.appName
            extraVisibleCondition: root.shouldShowTooltip && !root.menuOpen
        }
    }

    Loader {
        id: menuLoader

        active: false

        sourceComponent: WMenu {
            downDirection: true
            hasIcons: true

            WMenuItem {
                icon.name: "open"
                text: root.services.i18n.tr("Open")
                onTriggered: {
                    root.services.apps.launch(root.appId);
                    root.bus.close("launcher", root.screenName);
                }
            }

            WMenuItem {
                icon.name: root.pinnedStart ? "pin-off" : "pin"
                text: root.pinnedStart
                    ? root.services.i18n.tr("Unpin from Start")
                    : root.services.i18n.tr("Pin to Start")
                onTriggered: root.pins.toggle(root.appId)
            }

            WMenuItem {
                icon.name: root.pinnedTaskbar ? "pin-off" : "pin"
                text: root.pinnedTaskbar
                    ? root.services.i18n.tr("Unpin from taskbar")
                    : root.services.i18n.tr("Pin to taskbar")
                onTriggered: root.services.apps.toggleBarPin(root.appId)
            }

            WMenuItem {
                icon.name: "wrench"
                text: root.services.i18n.tr("Properties")
                onTriggered: root.services.apps.showProperties?.(root.appId)
            }
        }
    }
}
