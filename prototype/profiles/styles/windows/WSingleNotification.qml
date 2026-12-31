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
    readonly property bool isPopup: !root.inCard
    readonly property var sender: root.isPopup ? root.services?.apps?.sender(String(root.notification?.appName ?? ""), String(root.notification?.appIcon ?? "")) ?? null : null
    // Only a picture the app sends. An icon name (image://icon/kwrite) is the app again, and that is
    // already in the header; image://icon//path/file.png is a file
    readonly property string picture: String(root.notification?.image ?? "").replace(/^image:\/\/icon\/(?!\/|%2F).*/i, "")
    property real dragDismissThreshold: 100
    property var services: Looks.services
    property var bus: Looks.bus
    property string screenName: ""

    signal groupExpandToggle()

    function dismiss(): void {
        if (root.isPopup)
            root.services.notifications.dismissPopup(root.notification.id);
        else
            root.services.notifications.dismiss(root.notification.id);
    }

    function invokeDefaultAction(): void {
        if (!root.notification.opens)
            return;
        root.services.notifications.invokeAction(root.notification.id, "default");
        if (root.isPopup)
            root.dismiss();
        else
            root.bus?.close("notifications", root.screenName);
    }

    hoverEnabled: true
    onClicked: {
        if (!drag.active && contentItem.x === 0)
            root.invokeDefaultAction();
    }
    implicitHeight: contentItem.implicitHeight
    implicitWidth: contentItem.implicitWidth

    Behavior on implicitHeight {
        Move {
            ms: 250
        }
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
        color: root.isPopup ? Looks.colors.bg0 : root.containsMouse ? Looks.colors.bg2Hover : Looks.colors.bg2
        radius: root.isPopup ? Looks.radius.large : Looks.radius.medium
        implicitHeight: notificationContent.implicitHeight + notificationContent.anchors.topMargin + contentItem.padding
        implicitWidth: notificationContent.implicitWidth + contentItem.padding * 2
        border.width: 1
        border.color: Looks.colors.bg2Border

        Behavior on x {
            Move {
                ms: 250
            }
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
            visible: root.isPopup
            iconName: root.sender?.icon ?? ""
            implicitSize: 16
            services: root.services
            tryCustomIcon: false
        }

        WText {
            visible: root.isPopup
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: root.sender?.name ?? ""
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

                onClicked: root.services.notifications.invokeAction(root.notification.id, actionButton.modelData.identifier)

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
        text: String(root.notification?.rich ?? "")
        onLinkActivated: link => {
            if (root.services?.notifications?.openLink(link) && root.bus)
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
                    text: String(root.notification?.timeStr ?? "")
                }

                FluentIcon {
                    id: expandChevron

                    genuine: true
                    icon: "chevron-down"
                    implicitSize: 10
                    rotation: root.expanded ? -180 : 0
                    color: expandButton.colForeground

                    Behavior on rotation {
                        Move {
                            ms: 170
                            curve: Motion.even
                        }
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
