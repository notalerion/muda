// Adapted from end-4/dots-hyprland (waffle/notificationCenter/WaffleNotificationCenter.qml
// and waffle/notificationPopup/WaffleNotificationPopup.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/windows"

WPanel {
    id: root

    // Folded stays folded the next time, as in Windows
    property bool calendarCollapsed: false
    readonly property bool isFocusedScreen: {
        if (root.services?.displays)
            return root.services.displays.shows(root.screenName);
        const fm = String(root.services?.wm?.focusedMonitor ?? "");
        return fm === "" || fm === root.screenName;
    }
    readonly property var rawPopups: root.services?.notifications?.popups ?? []
    readonly property var popupEntries: {
        const list = root.rawPopups;
        const result = [];
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            if (!n)
                continue;
            result.push({
                id: n.id ?? n.notificationId ?? "",
                notificationId: n.id ?? n.notificationId ?? "",
                summary: n.summary ?? "",
                body: n.body ?? "",
                appName: n.appName ?? "",
                appIcon: n.appIcon ?? "",
                image: n.image ?? "",
                urgency: n.urgency ?? 1,
                timeStr: n.timeStr ?? "",
                time: n.time ?? 0,
                actions: n.actions ?? [],
                popup: true
            });
        }
        return result;
    }
    property bool popupsKept: false
    readonly property bool popupsVisible: root.committed && root.isFocusedScreen && !root.open
        && !(root.services?.session?.locked ?? false)
        && !(root.services?.notifications?.muted ?? false)
        && root.popupsKept

    slot: "notifications"
    edges: ["top", "bottom", "right"]

    view: NotificationCenterContent {
        services: root.services
        bus: root.bus
        screenName: root.screenName
        barAtBottom: root.barAtBottom
        force2CharDayOfWeek: root.tokens?.force2CharDayOfWeek !== false
        collapsed: root.calendarCollapsed
        showClock: Boolean(root.tokens?.showClock)
        onToggleCollapsed: root.calendarCollapsed = !root.calendarCollapsed
    }

    function keepPopups(): void {
        if (root.popupEntries.length > 0) {
            lastOut.stop();
            root.popupsKept = true;
        } else if (root.popupsKept) {
            lastOut.restart();
        }
    }

    onPopupEntriesChanged: root.keepPopups()

    Timer {
        id: lastOut

        interval: Motion.move + 50
        onTriggered: root.popupsKept = false
    }

    Component.onCompleted: root.keepPopups()

    Loader {
        active: root.popupsVisible
        sourceComponent: PopupWindow {}
    }

    // qmllint disable uncreatable-type
    component PopupWindow: PanelWindow {
        // qmllint enable uncreatable-type
        id: popupWin

        screen: root.screen
        visible: root.popupsVisible
        color: "transparent"
        exclusiveZone: 0

        WlrLayershell.namespace: "muda-proto-notifications-popup-windows"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Normal
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        anchors {
            top: true
            right: true
            bottom: true
        }

        mask: Region {
            item: popupArea
        }

        implicitWidth: popupList.implicitWidth

        Item {
            id: popupArea

            anchors.fill: popupList
            anchors.margins: popupList.topMargin
        }

        WNotificationList {
            id: popupList

            anchors {
                bottom: root.barAtBottom ? parent.bottom : undefined
                top: root.barAtBottom ? undefined : parent.top
                right: parent.right
                left: parent.left
            }

            leftMargin: 16
            rightMargin: 16
            topMargin: 16
            bottomMargin: 16

            implicitWidth: 396
            height: Math.min(shownHeight + topMargin + bottomMargin, parent.height)
            spacing: 12

            // A toast comes in from the right edge
            add: Transition {
                NumberAnimation {
                    property: "x"
                    from: popupList.width
                    to: 0
                    duration: Motion.toastIn
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Motion.enter
                }
            }
            populate: popupList.add

            model: ScriptModel {
                values: root.popupEntries
                objectProp: "id"
            }

            delegate: WSingleNotification {
                id: popupNotif

                required property var modelData

                notification: popupNotif.modelData
                services: root.services
                bus: root.bus
                screenName: root.screenName
                width: ListView.view ? (ListView.view.width - ListView.view.leftMargin - ListView.view.rightMargin) : 364
            }
        }
    }
}
