// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell

MouseArea {
    id: root

    required property var notification
    property bool expanded: (root.notification?.actions?.length ?? 0) > 0
    // In the notification centre: a card under the name of its app
    property bool inCard: false
    property string groupExpandControlMessage: ""
    readonly property bool isPopup: Boolean(root.notification?.popup ?? false)
    readonly property string rawAppName: String(root.notification?.appName ?? "")
    readonly property string rawAppIcon: String(root.notification?.appIcon ?? "")
    // Only a picture the app sends. An icon name (image://icon/kwrite) is the app again, and that is
    // already in the header; image://icon//path/file.png is a file
    readonly property string picture: String(root.notification?.image ?? "").replace(/^image:\/\/icon\/(?!\/|%2F).*/i, "")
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
    readonly property string displayAppIcon: String(root.appIdentity?.iconPath || root.services?.apps?.iconForAny?.([root.rawAppIcon, root.rawAppName]) || root.rawAppIcon)
    readonly property string displayAppName: String(root.appIdentity?.name || root.rawAppName)
    property real dragDismissThreshold: 100
    property var services: Looks.services
    property var bus: Looks.bus
    property string screenName: ""

    signal groupExpandToggle()

    function notifId(): var {
        return root.notification?.id ?? root.notification?.notificationId ?? "";
    }

    function dismiss(): void {
        const nid = root.notifId();
        Qt.callLater(() => {
            if (root.isPopup && root.services?.notifications?.dismissPopup)
                root.services.notifications.dismissPopup(nid);
            else if (root.services?.notifications?.dismiss)
                root.services.notifications.dismiss(nid);
        });
        removeAnimation.start();
    }

    // Any app or website can send this text. Escape all of it, then put back a few harmless tags,
    // so nothing in it can make the shell load an address.
    function sanitizeHtml(html: string): string {
        return html.replace(/\s*<img\b[^>]*>/gi, "")
            .replace(/&(?!(?:amp|lt|gt|quot|apos|#\d{1,6});)/g, "&amp;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;")
            .replace(/&lt;(\/?[biu])&gt;/gi, "<$1>")
            .replace(/&lt;br\s*\/?&gt;/gi, "<br>")
            .replace(/&lt;a\s+href=(["'])((?:https?|mailto):[^"'\s]*)\1[^"']*?&gt;([\s\S]*?)&lt;\/a&gt;/gi, '<a href="$2">$3</a>');
    }

    function invokeDefaultAction(): void {
        const actions = root.notification?.actions ?? [];
        const def = actions.find(a => String(a?.identifier ?? a?.id ?? "") === "default");
        if (!def)
            return;
        const nid = root.notifId();
        if (root.services?.notifications?.invokeAction)
            root.services.notifications.invokeAction(nid, "default");
        else if (def.invoke)
            def.invoke();
        if (root.isPopup)
            root.dismiss();
        else if (root.bus)
            root.bus.close("notifications", root.screenName);
    }

    hoverEnabled: true
    onClicked: {
        if (!drag.active && contentItem.x === 0)
            root.invokeDefaultAction();
    }
    implicitHeight: contentItem.implicitHeight
    implicitWidth: contentItem.implicitWidth

    WNotificationDismissAnim {
        id: removeAnimation

        target: root
    }

    Behavior on implicitHeight {
        animation: Looks.transition.enter.createObject(root)
    }

    drag {
        axis: Drag.XAxis
        target: contentItem
        minimumX: 0
        onActiveChanged: {
            if (drag.active)
                return;
            if (contentItem.x > root.dragDismissThreshold)
                root.dismiss();
            else
                contentItem.x = 0;
        }
    }

    Rectangle {
        id: contentItem

        readonly property real padding: 12

        width: parent.width
        color: root.isPopup ? Looks.colors.bg0 : root.inCard ? (root.containsMouse ? Looks.colors.bg2Hover : Looks.colors.bg2) : "transparent"
        radius: root.isPopup ? Looks.radius.large : Looks.radius.medium
        implicitHeight: notificationContent.implicitHeight + notificationContent.anchors.topMargin + contentItem.padding
        implicitWidth: notificationContent.implicitWidth + contentItem.padding * 2
        border.width: root.isPopup || root.inCard ? 1 : 0
        border.color: Looks.colors.bg2Border

        Behavior on x {
            animation: Looks.transition.enter.createObject(contentItem)
        }

        ColumnLayout {
            id: notificationContent

            anchors.fill: parent
            anchors.margins: contentItem.padding
            anchors.topMargin: root.isPopup ? contentItem.padding : 8
            spacing: root.isPopup ? 12 : 8

            SingleNotificationHeader {
                Layout.fillWidth: true
            }

            Item {
                id: actualContent

                property real spacing: 16

                Layout.fillWidth: true
                Layout.fillHeight: true
                implicitHeight: Math.max(contentColumn.implicitHeight, imageLoader.height)
                implicitWidth: contentColumn.implicitWidth

                Loader {
                    id: imageLoader

                    anchors {
                        top: parent.top
                        left: parent.left
                    }
                    active: root.picture !== ""

                    // The sender is a circle, as Windows draws people
                    sourceComponent: Item {
                        id: avatarBox

                        // qmllint disable missing-property
                        readonly property bool shown: avatarBox.visible && (avatarBox.QsWindow.window?.visible ?? true)
                        // qmllint enable missing-property

                        width: 48
                        height: 48

                        StyledImage {
                            id: picture

                            anchors.fill: parent
                            visible: false
                            cache: false
                            source: root.picture
                            fillMode: Image.PreserveAspectCrop
                        }

                        Image {
                            id: circle

                            anchors.fill: parent
                            visible: false
                            sourceSize: Qt.size(48, 48)
                            source: avatarBox.shown && picture.status === Image.Ready
                                ? "data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 48 48'%3E%3Ccircle cx='24' cy='24' r='24' fill='black'/%3E%3C/svg%3E"
                                : ""
                        }

                        MultiEffect {
                            anchors.fill: parent
                            visible: avatarBox.shown && picture.status === Image.Ready
                            source: picture
                            maskEnabled: true
                            maskSource: circle
                            maskThresholdMin: 0.5
                            maskSpreadAtMin: 1
                        }
                    }
                }

                ColumnLayout {
                    id: contentColumn

                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                    }
                    spacing: 3

                    SummaryText {
                        id: summaryText

                        Layout.leftMargin: imageLoader.active ? imageLoader.width + actualContent.spacing : 0
                    }

                    BodyText {
                        Layout.leftMargin: imageLoader.active ? imageLoader.width + actualContent.spacing : 0
                    }
                }
            }

            ActionsRow {
                Layout.fillWidth: true
            }

            GroupExpandButton {
                Layout.bottomMargin: 2
            }
        }
    }

    component SingleNotificationHeader: RowLayout {
        spacing: 8

        // A toast names its app, a card says when
        WAppIcon {
            visible: root.isPopup && root.displayAppIcon !== ""
            iconName: root.displayAppIcon
            implicitSize: 16
            services: root.services
            tryCustomIcon: false
        }

        WText {
            visible: root.isPopup
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: root.displayAppName
        }

        ExpandButton {
            Layout.alignment: Qt.AlignVCenter
        }

        Item {
            visible: !root.isPopup
            Layout.fillWidth: true
        }

        NotificationHeaderButton {
            opacity: (root.containsMouse || hovered || root.isPopup) ? 1 : 0
            icon.name: "dismiss"
            implicitSize: 16
            Accessible.name: "Dismiss"
            onClicked: root.dismiss()
        }
    }

    component ActionsRow: RowLayout {
        visible: root.expanded && (root.notification?.actions?.length ?? 0) > 0
        uniformCellSizes: true

        Repeater {
            model: root.notification?.actions ?? []

            delegate: WBorderedButton {
                id: actionButton

                required property var modelData

                Layout.fillHeight: true
                Layout.fillWidth: true
                verticalPadding: 7
                horizontalPadding: 12
                text: String(actionButton.modelData?.text ?? "")
                implicitHeight: actionButtonText.implicitHeight + verticalPadding * 2

                onClicked: {
                    const nid = root.notifId();
                    const actionId = String(actionButton.modelData?.identifier ?? actionButton.modelData?.id ?? "");
                    if (root.services?.notifications?.invokeAction && actionId !== "")
                        root.services.notifications.invokeAction(nid, actionId);
                    else if (actionButton.modelData?.invoke)
                        actionButton.modelData.invoke();
                }

                contentItem: WText {
                    id: actionButtonText

                    text: actionButton.text
                    font.pixelSize: Looks.font.pixelSize.large
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }
            }
        }
    }

    component SummaryText: WText {
        Layout.fillWidth: true
        elide: Text.ElideRight
        text: String(root.notification?.summary ?? "")
        font.pixelSize: Looks.font.pixelSize.large
        font.weight: root.isPopup ? Looks.font.weight.strong : Looks.font.weight.regular
    }

    component BodyText: WText {
        Layout.fillWidth: true
        Layout.fillHeight: true
        elide: Text.ElideRight
        verticalAlignment: Text.AlignTop
        wrapMode: Text.Wrap
        maximumLineCount: root.expanded ? 100 : 2
        font.pixelSize: Looks.font.pixelSize.large
        color: Looks.colors.subfg
        textFormat: Text.StyledText
        text: {
            const rawBody = String(root.notification?.body ?? "");
            const appName = String(root.notification?.appName || root.notification?.summary || "");
            return root.sanitizeHtml(NotificationUtils.processNotificationBody(rawBody, appName)).replace(/\n/g, "<br>");
        }
        onLinkActivated: link => {
            const url = String(link ?? "").trim();
            if (!/^(?:https?|mailto):/i.test(url))
                return;
            Qt.openUrlExternally(url);
            if (root.bus)
                root.bus.close("notifications", root.screenName);
        }
    }

    component ExpandButton: NotificationHeaderButton {
        id: expandButton

        implicitWidth: expandButtonContent.implicitWidth
        onClicked: root.expanded = !root.expanded

        contentItem: Item {
            id: expandButtonContent

            implicitWidth: expandButtonRow.implicitWidth
            implicitHeight: expandButtonRow.implicitHeight

            RowLayout {
                id: expandButtonRow

                anchors.centerIn: parent
                spacing: 4

                WText {
                    visible: !root.isPopup
                    color: expandButton.colForeground
                    text: {
                        const pre = String(root.notification?.timeStr ?? "");
                        return pre !== "" ? pre : NotificationUtils.getFriendlyNotifTimeString(root.notification?.time);
                    }
                }

                FluentIcon {
                    id: expandChevron

                    genuine: true
                    icon: "chevron-down"
                    implicitSize: 10
                    rotation: root.expanded ? -180 : 0
                    color: expandButton.colForeground

                    Behavior on rotation {
                        animation: Looks.transition.rotate.createObject(expandChevron)
                    }
                }
            }
        }
    }

    component GroupExpandButton: AcrylicButton {
        id: groupExpandButton

        visible: root.groupExpandControlMessage !== ""
        horizontalPadding: 10
        implicitHeight: 26
        implicitWidth: expandButtonText.implicitWidth + horizontalPadding * 2
        onClicked: root.groupExpandToggle()

        contentItem: Item {
            WText {
                id: expandButtonText

                anchors.centerIn: parent
                text: root.groupExpandControlMessage
            }
        }
    }
}
