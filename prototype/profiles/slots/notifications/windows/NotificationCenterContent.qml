// Adapted from end-4/dots-hyprland (waffle/notificationCenter/NotificationCenterContent.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

Item {
    id: root

    signal closed
    signal toggleCollapsed()

    required property var services
    required property var bus
    property string screenName: ""
    property bool barAtBottom: true
    property bool collapsed: false
    property bool showClock: false
    property bool force2CharDayOfWeek: true
    property real visualMargin: 12
    property bool startOpen: false
    property real openProgress: 0

    function open(): void {
        closeAnim.stop();
        calendarWidget.resetToToday();
        notifPaneContent.resetScroll();
        root.openProgress = 0;
        openAnim.start();
        root.forceActiveFocus();
    }

    function close(): void {
        openAnim.stop();
        if (!closeAnim.running)
            closeAnim.start();
    }

    Component.onCompleted: {
        if (root.startOpen)
            root.open();
    }

    implicitWidth: contentLayout.implicitWidth + root.visualMargin * 2
    implicitHeight: contentLayout.implicitHeight + root.visualMargin * 2

    focus: true
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            root.close();
            event.accepted = true;
        }
    }

    PropertyAnimation {
        id: openAnim

        target: root
        property: "openProgress"
        to: 1
        duration: 250
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0, 0, 0, 1, 1, 1]
    }

    SequentialAnimation {
        id: closeAnim

        PropertyAnimation {
            target: root
            property: "openProgress"
            to: 0
            duration: 167
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [1, 0, 1, 1, 1, 1]
        }
        ScriptAction {
            script: root.closed()
        }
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
        opacity: root.openProgress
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
                            const list = root.visible ? (root.services?.notifications?.list ?? []) : [];
                            if (list.length > 0) {
                                const available = contentLayout.height - calendarPane.height - contentLayout.spacing - notificationPane.borderWidth * 2;
                                return Math.max(230, Math.min(available, notifPaneContent.wantedHeight));
                            }
                            return 230;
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
