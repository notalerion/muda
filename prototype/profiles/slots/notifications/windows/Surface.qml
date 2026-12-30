// Adapted from end-4/dots-hyprland (waffle/notificationCenter/WaffleNotificationCenter.qml
// and waffle/notificationPopup/WaffleNotificationPopup.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/windows"

Scope {
    id: root

    required property ShellScreen screen
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-proto-notifications-windows"
    readonly property int reportedExclusiveZone: 0

    readonly property string myScreenName: root.screen ? root.screen.name : ""
    readonly property bool isFocusedScreen: {
        if (root.services?.displays)
            return root.services.displays.shows(root.myScreenName);
        const fm = String(root.services?.wm?.focusedMonitor ?? "");
        return fm === "" || fm === root.myScreenName;
    }
    readonly property bool barAtBottom: root.services?.taskbar?.get("place") === "top" ? false : root.tokens?.barAtBottom !== undefined ? Boolean(root.tokens.barAtBottom) : true
    readonly property bool force2CharDayOfWeek: Boolean(root.tokens?.force2CharDayOfWeek ?? true)

    property bool centerOpen: false
    property bool centerActive: false
    property bool backdropDue: false
    property bool warmed: false
    // Folded stays folded the next time, as in Windows
    property bool calendarCollapsed: false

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
    readonly property bool popupsVisible: root.committed && root.isFocusedScreen && !root.centerOpen
        && !(root.services?.session?.locked ?? false)
        && !(root.services?.notifications?.dnd ?? false)
        && root.popupEntries.length > 0

    readonly property bool visible: root.committed && (root.centerActive || root.popupsVisible)
    readonly property bool backingWindowVisible: Boolean((centerLoader.item as CenterWindow)?.backingWindowVisible || (popupLoader.item as PopupWindow)?.backingWindowVisible)

    function syncTheme(): void {
        Looks.sync(root.tokens, root.services, root.bus);
    }

    Component.onCompleted: {
        syncTheme();
        if (root.bus && root.bus.isOpen("notifications", root.myScreenName)) {
            root.centerOpen = true;
            root.centerActive = true;
            root.warmed = true;
        }
    }
    onTokensChanged: syncTheme()

    onCommittedChanged: {
        if (!root.committed) {
            root.centerOpen = false;
            root.centerActive = false;
        }
    }

    PanelLife {
        bus: root.bus
        slot: "notifications"
        screenName: root.screen ? root.screen.name : ""
        committed: root.committed
        built: root.warmed
        showing: root.centerActive
        onBuild: root.warmed = true
        onRelease: root.warmed = false
    }

    Connections {
        target: root.services?.profile ?? null

        function onModeChanged(): void {
            root.syncTheme();
        }
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "notifications")
                return;
            if (screenName !== "" && screenName !== root.myScreenName)
                return;
            root.centerOpen = isOpen;
            if (isOpen) {
                if (!root.warmed || centerLoader.status !== Loader.Ready) {
                    centerLoader.asynchronous = false;
                    root.warmed = true;
                }
                root.centerActive = true;
                const win = centerLoader.item as CenterWindow;
                if (win)
                    win.requestOpen();
            } else if (centerLoader.item) {
                const win = centerLoader.item as CenterWindow;
                if (win)
                    win.requestClose();
                else
                    root.centerActive = false;
            } else {
                root.centerActive = false;
            }
        }
    }

    // What catches the clicks beside the panel is a window as large as the screen: made after the way in, not during it
    onCenterActiveChanged: root.backdropDue = false

    Timer {
        interval: 300
        running: root.centerActive
        onTriggered: root.backdropDue = root.centerActive
    }

    Loader {
        active: root.committed && root.centerActive && root.backdropDue

        // qmllint disable uncreatable-type
        sourceComponent: PanelWindow {
            // qmllint enable uncreatable-type
            id: backdropWin

            screen: root.screen
            visible: root.committed && root.centerActive
            color: "transparent"
            exclusiveZone: 0

            // Not where the panel is: which of the two windows lies on top is up to the compositor
            mask: Region {
                width: backdropWin.width
                height: backdropWin.height

                Region {
                    x: backdropWin.width - width
                    y: 0
                    width: (centerLoader.item as CenterWindow)?.width ?? 0
                    height: backdropWin.height
                    intersection: Intersection.Subtract
                }
            }

            WlrLayershell.namespace: "muda-proto-notifications-backdrop-windows"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Normal
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.bus.close("notifications", root.myScreenName)
            }
        }
    }

    Loader {
        id: centerLoader

        asynchronous: !root.centerActive
        active: root.committed && (root.warmed || root.centerActive)
        sourceComponent: CenterWindow {}
    }

    Loader {
        id: popupLoader

        active: root.popupsVisible
        sourceComponent: PopupWindow {}
    }

    // qmllint disable uncreatable-type
    component CenterWindow: PanelWindow {
        // qmllint enable uncreatable-type
        id: centerWin

        function requestOpen(): void {
            centerContent.open();
        }

        function requestClose(): void {
            centerContent.close();
        }

        screen: root.screen
        visible: root.committed && root.centerActive
        color: "transparent"
        exclusiveZone: 0
        implicitWidth: Math.max(1, Math.ceil(centerContent.implicitWidth) + 8)

        WlrLayershell.namespace: "muda-proto-notifications-windows"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Normal
        WlrLayershell.keyboardFocus: centerWin.visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        anchors {
            top: true
            bottom: true
            right: true
        }

        Item {
            anchors.fill: parent
            focus: centerWin.visible
            Keys.onEscapePressed: root.bus.close("notifications", root.myScreenName)

            NotificationCenterContent {
                id: centerContent

                anchors {
                    top: parent.top
                    bottom: parent.bottom
                    right: parent.right
                }
                visible: centerWin.visible
                services: root.services
                bus: root.bus
                screenName: root.myScreenName
                barAtBottom: root.barAtBottom
                force2CharDayOfWeek: root.force2CharDayOfWeek
                collapsed: root.calendarCollapsed
                showClock: Boolean(root.tokens?.showClock)
                startOpen: root.centerActive
                onToggleCollapsed: root.calendarCollapsed = !root.calendarCollapsed

                onClosed: {
                    root.centerOpen = false;
                    root.centerActive = false;
                    if (root.bus && root.bus.isOpen("notifications", root.myScreenName))
                        root.bus.close("notifications", root.myScreenName);
                }
            }
        }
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
            item: popupList.contentItem
        }

        implicitWidth: popupList.implicitWidth

        WListView {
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
            height: Math.min(contentHeight + topMargin + bottomMargin, parent.height)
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
            remove: Transition {
                NumberAnimation {
                    property: "opacity"
                    to: 0
                    duration: Motion.panelOut
                }
            }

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
                screenName: root.myScreenName
                width: ListView.view ? (ListView.view.width - ListView.view.leftMargin - ListView.view.rightMargin) : 364
            }
        }
    }
}
