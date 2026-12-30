// Adapted from end-4/dots-hyprland (waffle/notificationCenter/WNotificationGroup.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../styles/windows"

MouseArea {
    id: root

    required property var notificationGroup
    required property var services
    required property var bus
    property string screenName: ""

    readonly property var notifications: root.notificationGroup?.notifications ?? []
    readonly property var firstNotification: root.notifications.length > 0 ? root.notifications[0] : null
    readonly property string rawAppName: String(root.notificationGroup?.appName ?? "")
    readonly property string rawAppIcon: String(root.notificationGroup?.appIcon ?? "")
    readonly property var appIdentity: {
        const rev = root.services?.apps?.identityRevision ?? 0;
        const appsSvc = root.services?.apps;
        if (!appsSvc || typeof appsSvc.identity !== "function" || rev < 0)
            return null;
        const candidates = [root.rawAppIcon, root.rawAppName];
        for (let i = 0; i < candidates.length; i++) {
            const candidate = candidates[i].trim();
            if (candidate === "")
                continue;
            const ident = appsSvc.identity(candidate);
            if (ident && ident.overridden)
                return ident;
        }
        return null;
    }
    readonly property string displayAppName: String(root.appIdentity?.name || (root.rawAppName.toLowerCase() === "muda" ? "System" : root.rawAppName))
    readonly property string displayAppIcon: String(root.appIdentity?.iconPath || root.services?.apps?.iconForAny?.([root.rawAppIcon, root.rawAppName]) || root.rawAppIcon)
    property bool expanded: false
    property real dragDismissThreshold: 100

    hoverEnabled: true
    implicitWidth: contentLayout.implicitWidth
    implicitHeight: contentLayout.implicitHeight

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    function dismissAll(): void {
        const list = root.notifications;
        for (let i = 0; i < list.length; i++) {
            const notif = list[i];
            const nid = notif?.id ?? notif?.notificationId ?? "";
            if (nid !== "" && root.services?.notifications?.dismiss) {
                Qt.callLater(() => {
                    root.services.notifications.dismiss(nid);
                });
            }
        }
        removeAnimation.start();
    }

    WNotificationDismissAnim {
        id: removeAnimation

        target: root
    }

    drag {
        axis: Drag.XAxis
        target: contentLayout
        minimumX: 0
        onActiveChanged: {
            if (drag.active)
                return;
            if (contentLayout.x > root.dragDismissThreshold)
                root.dismissAll();
            else
                contentLayout.x = 0;
        }
    }

    ColumnLayout {
        id: contentLayout

        width: root.width
        spacing: 0

        Behavior on x {
            animation: Looks.transition.enter.createObject(contentLayout)
        }

        GroupHeader {
            id: notifHeader

            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 13
            Layout.topMargin: 6
            Layout.bottomMargin: 6
        }

        WListView {
            Layout.leftMargin: 5
            Layout.rightMargin: 5
            Layout.bottomMargin: 4
            Layout.fillWidth: true
            implicitWidth: notifHeader.implicitWidth
            implicitHeight: contentHeight
            interactive: false
            spacing: 4

            model: ScriptModel {
                values: root.expanded ? root.notifications.slice() : root.notifications.slice(0, 1)
                objectProp: "id"
            }

            delegate: WSingleNotification {
                id: singleNotif

                required property int index
                required property var modelData

                width: ListView.view ? ListView.view.width : contentLayout.width
                notification: singleNotif.modelData
                inCard: true
                services: root.services
                bus: root.bus
                screenName: root.screenName

                groupExpandControlMessage: {
                    if (root.notifications.length <= 1)
                        return "";
                    if (!root.expanded)
                        return root.notifications.length === 2 ? root.tr("+1 notification") : root.tr("+%1 notifications").arg(root.notifications.length - 1);
                    if (singleNotif.index === root.notifications.length - 1)
                        return root.tr("See fewer");
                    return "";
                }
                onGroupExpandToggle: root.expanded = !root.expanded
            }
        }
    }

    component GroupHeader: MouseArea {
        id: headerMouseArea

        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        implicitWidth: appHeader.implicitWidth
        implicitHeight: Math.max(24, appHeader.implicitHeight)

        RowLayout {
            id: appHeader

            anchors.fill: parent
            spacing: 8

            WNotificationAppIcon {
                Layout.alignment: Qt.AlignVCenter
                icon: root.displayAppIcon
                services: root.services
            }

            WText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignLeft
                elide: Text.ElideRight
                font.pixelSize: Looks.font.pixelSize.large
                text: root.displayAppName
            }

            // Settings and clear, only under the pointer
            NotificationHeaderButton {
                opacity: root.containsMouse || headerMouseArea.containsMouse || hovered || clearButton.hovered ? 1 : 0
                visible: typeof root.services?.session?.openSettings === "function"
                Layout.alignment: Qt.AlignVCenter
                Layout.rightMargin: 14
                icon.name: "more"
                implicitSize: 16
                Accessible.name: root.tr("Settings for notifications")
                onClicked: {
                    root.bus?.close("notifications", root.screenName);
                    root.services.session.openSettings("notifications");
                }
            }

            NotificationHeaderButton {
                id: clearButton

                opacity: root.containsMouse || headerMouseArea.containsMouse || hovered ? 1 : 0
                Layout.alignment: Qt.AlignVCenter
                icon.name: "dismiss"
                implicitSize: 16
                Accessible.name: root.tr("Clear all notifications for this app")
                onClicked: root.dismissAll()
            }
        }
    }
}
