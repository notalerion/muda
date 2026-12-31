// Adapted from end-4/dots-hyprland (waffle/notificationCenter/NotificationPaneContent.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../styles/windows"

FooterRectangle {
    id: root

    required property var services
    required property var bus
    property string screenName: ""
    property bool panelVisible: true

    function resetScroll(): void {
        groupList.contentY = 0;
    }

    readonly property var notificationList: root.panelVisible ? (root.services?.notifications?.list ?? []) : []
    readonly property var groupedNotifications: {
        const list = root.notificationList;
        const map = ({});
        const order = [];
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            if (!n)
                continue;
            const appName = String(n.appName || root.tr("System"));
            if (!map[appName]) {
                map[appName] = {
                    appName: appName,
                    appIcon: String(n.appIcon ?? ""),
                    notifications: []
                };
                order.push(appName);
            }
            if (map[appName].appIcon === "" && n.appIcon)
                map[appName].appIcon = String(n.appIcon);
            map[appName].notifications.push(n);
        }
        return order.map(name => map[name]);
    }

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    // Tall enough for every group; the centre limits it to the room there is
    readonly property real wantedHeight: headerRow.implicitHeight + groupList.shownHeight + contentLayout.spacing + 16

    implicitHeight: 230

    ColumnLayout {
        id: contentLayout

        anchors.fill: parent
        anchors.margins: 4
        spacing: 12

        RowLayout {
            id: headerRow

            Layout.fillWidth: true
            Layout.leftMargin: 12
            Layout.rightMargin: 12
            Layout.topMargin: 8
            spacing: 8

            WText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignLeft
                elide: Text.ElideRight
                text: root.tr("Notifications")
                font.pixelSize: Looks.font.pixelSize.large
            }

            SmallBorderedIconButton {
                iconName: "alert-snooze"
                checked: Boolean(root.services?.notifications?.dnd ?? false)
                onClicked: {
                    if (root.services?.notifications?.toggleDnd)
                        root.services.notifications.toggleDnd();
                }
            }

            SmallBorderedIconAndTextButton {
                visible: root.notificationList.length > 0
                iconVisible: false
                text: root.tr("Clear all")
                onClicked: {
                    if (root.services?.notifications?.clearAll)
                        root.services.notifications.clearAll();
                }
            }
        }

        WNotificationList {
            id: groupList

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: -4 // edge to edge; the pane rounds the corners
            Layout.topMargin: 0
            clip: true

            model: ScriptModel {
                values: root.groupedNotifications
                objectProp: "appName"
            }

            delegate: WNotificationGroup {
                id: groupItem

                required property var modelData

                width: ListView.view ? ListView.view.width : contentLayout.width
                notificationGroup: groupItem.modelData
                services: root.services
                bus: root.bus
                screenName: root.screenName
            }

            WText {
                visible: root.notificationList.length === 0
                anchors.centerIn: parent
                horizontalAlignment: Text.AlignHCenter
                text: root.tr("No new notifications")
            }
        }
    }
}
