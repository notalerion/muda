// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/WaffleBarContent.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

Rectangle {
    id: root

    required property var tokens
    required property var services
    required property var bus
    required property string screenName
    property string openSlot: ""

    readonly property bool barAtBottom: root.tokens?.bottom !== false
    property bool mainBar: true
    // What the user chose; a style can leave a button out
    readonly property var options: root.services.taskbar
    readonly property bool preferLeftAlign: root.options.get("alignment") === "left" || Boolean(root.tokens?.leftAlignApps ?? false)
    readonly property bool showWidgets: root.mainBar && root.tokens?.showWidgets === true && root.options.get("widgets")
    readonly property bool showSearch: root.tokens?.showSearch !== false && root.options.get("search")
    readonly property bool showTaskView: root.tokens?.showTaskView !== false && root.options.get("taskView")
    readonly property bool busy: tasks.busy || Boolean(OpenPopup.current)

    function openBarMenu(x: real): void {
        menuPlace.x = x;
        barMenu.open();
    }

    // The bar itself, between the buttons
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: OpenPopup.current?.close()
        onClicked: event => {
            if (event.button === Qt.RightButton)
                root.openBarMenu(event.x);
            else
                root.bus.closeAll(root.screenName);
        }
    }

    Item {
        id: menuPlace

        width: 1
        height: parent.height
    }

    BarMenu {
        id: barMenu

        anchorItem: menuPlace
        barAtBottom: root.barAtBottom
        model: [
            {
                iconName: "desktop",
                text: root.services.i18n.tr("Task Manager"),
                action: () => root.services.session.execApp("taskManager")
            },
            {
                iconName: "settings",
                text: root.services.i18n.tr("Taskbar settings"),
                action: () => root.services.session.openSettings("taskbar")
            }
        ]
    }

    // From the buttons themselves: the rows change with the alignment, which would ask itself
    readonly property real sideWidth: Math.max(root.showWidgets ? widgetsButton.implicitWidth : 0,
        (root.mainBar ? tray.implicitWidth + systemButton.implicitWidth : 0) + timeButton.implicitWidth + 12)
    readonly property real staticAppsWidth: 44 * (1 + (root.showSearch ? 1 : 0) + (root.showTaskView ? 1 : 0))
    // Fall back to left alignment on narrow/portrait monitors so center apps never collide with system tray.
    readonly property bool effectiveLeftAlign: root.preferLeftAlign || (root.width > 0 && root.width < (root.sideWidth * 2 + root.staticAppsWidth + 96))
    readonly property real availableTasksWidth: Math.max(
        48,
        root.effectiveLeftAlign
            ? (root.width - rightRow.implicitWidth - root.staticAppsWidth - 20)
            : (root.width - root.sideWidth * 2 - root.staticAppsWidth - 24)
    )

    color: Looks.colors.bg0
    implicitHeight: Number(root.tokens?.thickness ?? 48)

    Rectangle {
        anchors {
            left: parent.left
            right: parent.right
            top: root.barAtBottom ? parent.top : undefined
            bottom: root.barAtBottom ? undefined : parent.bottom
        }
        color: Looks.colors.bg0Border
        implicitHeight: 1
    }

    // Left zone: Widgets button (when apps are centered)
    RowLayout {
        id: leftRow

        anchors {
            top: parent.top
            bottom: parent.bottom
            left: parent.left
        }
        spacing: 0
        visible: root.showWidgets && !root.effectiveLeftAlign

        WidgetsButton {
            id: widgetsButton

            services: root.services
            bus: root.bus
            screenName: root.screenName
            barAtBottom: root.barAtBottom
            leftAlignApps: false
            openSlot: root.openSlot
        }
    }

    // Center (or left-aligned) zone: Start, Search, Task View, Tasks
    RowLayout {
        id: appsRow

        anchors {
            top: parent.top
            bottom: parent.bottom
        }
        x: root.effectiveLeftAlign ? 10 : Math.round((root.width - appsRow.width) / 2)
        spacing: 0

        StartButton {
            id: startButton

            services: root.services
            bus: root.bus
            screenName: root.screenName
            barAtBottom: root.barAtBottom
            openSlot: root.openSlot
        }

        SearchButton {
            id: searchButton

            altAction: () => root.openBarMenu(searchButton.mapToItem(root, searchButton.width / 2, 0).x)
            visible: root.showSearch
            services: root.services
            bus: root.bus
            screenName: root.screenName
            barAtBottom: root.barAtBottom
            openSlot: root.openSlot
        }

        TaskViewButton {
            id: taskViewButton

            altAction: () => root.openBarMenu(taskViewButton.mapToItem(root, taskViewButton.width / 2, 0).x)
            visible: root.showTaskView
            services: root.services
            bus: root.bus
            screenName: root.screenName
            barAtBottom: root.barAtBottom
            openSlot: root.openSlot
        }

        Tasks {
            id: tasks

            screenName: root.screenName
            mainBar: root.mainBar
            services: root.services
            barAtBottom: root.barAtBottom
            maxAvailableWidth: root.availableTasksWidth
            onAppClicked: root.bus.closeAll(root.screenName)
        }
    }

    // Right zone: optional Widgets (left-aligned mode), Tray, System indicators, Clock/Notifications
    RowLayout {
        id: rightRow

        anchors {
            top: parent.top
            bottom: parent.bottom
            right: parent.right
        }
        spacing: 0

        WidgetsButton {
            visible: root.showWidgets && root.effectiveLeftAlign && root.width >= 540
            services: root.services
            bus: root.bus
            screenName: root.screenName
            barAtBottom: root.barAtBottom
            leftAlignApps: true
            openSlot: root.openSlot
        }

        // The other taskbars only have the clock, as in Windows
        Tray {
            id: tray

            visible: root.mainBar
            services: root.services
            barAtBottom: root.barAtBottom
        }

        ClipboardButton {
            visible: root.mainBar && root.options.get("clipboard") && root.services.clipboard.available
            services: root.services
            bus: root.bus
            screenName: root.screenName
            barAtBottom: root.barAtBottom
            openSlot: root.openSlot
        }

        SystemButton {
            id: systemButton

            visible: root.mainBar
            services: root.services
            bus: root.bus
            screenName: root.screenName
            barAtBottom: root.barAtBottom
            openSlot: root.openSlot
        }

        TimeButton {
            id: timeButton

            services: root.services
            bus: root.bus
            screenName: root.screenName
            barAtBottom: root.barAtBottom
            openSlot: root.openSlot
        }

        ShowDesktopButton {
            Layout.fillHeight: true
            enabled: root.options.get("corner")
            services: root.services
            barAtBottom: root.barAtBottom
        }
    }
}
