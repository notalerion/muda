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

    readonly property var groups: root.panelVisible ? (root.services?.notifications?.groups ?? []) : []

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
                onClicked: root.services.notifications.toggleDnd()
            }

            SmallBorderedIconAndTextButton {
                visible: root.groups.length > 0
                iconVisible: false
                text: root.tr("Clear all")
                onClicked: root.services.notifications.clearAll()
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
                values: root.groups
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
                visible: root.groups.length === 0
                anchors.centerIn: parent
                horizontalAlignment: Text.AlignHCenter
                text: root.tr("No new notifications")
            }
        }
    }
}
