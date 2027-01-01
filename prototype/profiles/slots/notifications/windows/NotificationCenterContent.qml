// Adapted from end-4/dots-hyprland (waffle/notificationCenter/NotificationCenterContent.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.pieces
import "../../../styles/windows"

PanelView {
    id: root

    signal toggleCollapsed()

    required property var services
    required property var bus
    property string screenName: ""
    property bool barAtBottom: true
    property bool collapsed: false
    property bool showClock: false
    property bool force2CharDayOfWeek: true
    property real visualMargin: 12
    readonly property real openProgress: way.progress

    motion: way
    onOpening: {
        calendarWidget.resetToToday();
        notifPaneContent.resetScroll();
    }

    implicitWidth: contentLayout.implicitWidth + root.visualMargin * 2
    implicitHeight: contentLayout.implicitHeight + root.visualMargin * 2

    PanelMotion {
        id: way

        solid: true
    }

    Item {
        id: panelContent

        anchors {
            top: parent.top
            bottom: parent.bottom
            right: parent.right
            margins: root.visualMargin
        }
        implicitWidth: contentLayout.implicitWidth
        implicitHeight: contentLayout.implicitHeight
        opacity: way.fade
        transform: Translate {
            x: (1 - root.openProgress) * (panelContent.implicitWidth + root.visualMargin)
        }

        ColumnLayout {
            id: contentLayout

            anchors {
                horizontalCenter: parent.horizontalCenter
                top: parent.top
                bottom: parent.bottom
            }
            spacing: 12

            Item {
                id: notificationArea

                Layout.fillHeight: true
                implicitWidth: notificationPane.implicitWidth

                WPane {
                    id: notificationPane

                    anchors {
                        bottom: parent.bottom
                        left: parent.left
                        right: parent.right
                    }

                    contentItem: NotificationPaneContent {
                        id: notifPaneContent

                        panelVisible: root.visible
                        services: root.services
                        bus: root.bus
                        screenName: root.screenName
                        implicitWidth: calendarColumnLayout.implicitWidth
                        implicitHeight: {
                            const available = contentLayout.height - calendarPane.height - contentLayout.spacing - notificationPane.borderWidth * 2;
                            return Math.max(230, Math.min(available, notifPaneContent.wantedHeight));
                        }
                    }
                }
            }

            WPane {
                id: calendarPane

                contentItem: WPanelPageColumn {
                    id: calendarColumnLayout

                    DateHeader {
                        Layout.fillWidth: true
                        services: root.services
                        collapsed: root.collapsed
                        showClock: root.showClock
                        onToggleCollapsed: root.toggleCollapsed()
                    }

                    WPanelSeparator {
                        visible: !root.collapsed
                    }

                    CalendarWidget {
                        id: calendarWidget

                        Layout.fillWidth: true
                        services: root.services
                        live: root.visible
                        collapsed: root.collapsed
                        force2CharDayOfWeek: root.force2CharDayOfWeek
                    }

                    WPanelSeparator {
                        visible: focusRow.visible
                    }

                    FocusRow {
                        id: focusRow

                        Layout.fillWidth: true
                        visible: typeof root.services?.notifications?.startFocus === "function"
                        services: root.services
                    }
                }
            }
        }
    }
}
