// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/tasks/WindowPreview.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Wayland
import qs.pieces
import "../../../styles/windows"

Button {
    id: root

    required property var toplevel
    required property var services
    property bool compact: false
    property bool showing: true
    property real previewWidthConstraint: 200
    property real previewHeightConstraint: 110

    signal windowActivated()

    readonly property bool isMinimized: Boolean(root.toplevel?.isMinimized)
    readonly property string windowAddress: String(root.toplevel?.address ?? "")
    readonly property string windowTitle: {
        const title = String(root.toplevel?.title ?? "");
        const apps = root.services.apps;
        const shown = typeof apps.formatTitle === "function" ? String(apps.formatTitle(root.windowAppId, title) ?? "") : title;
        return shown || root.windowAppId;
    }
    readonly property string windowAppId: String(root.toplevel?.appId ?? "")

    readonly property alias dragged: hold.containsDrag

    DragHold {
        id: hold

        anchors.fill: parent
        onHeld: {
            root.services.taskbar?.bringWindow(root.toplevel);
            root.windowActivated();
        }
    }

    padding: 5
    Layout.fillHeight: !root.compact

    function closeWindow(): void {
        if (root.windowAddress !== "")
            root.services.wm.closeWindow(root.windowAddress);
    }

    TapHandler {
        acceptedButtons: Qt.MiddleButton
        onTapped: root.closeWindow()
    }

    onClicked: {
        if (root.windowAddress !== "") {
            if (root.isMinimized)
                root.services.wm.restoreWindow(root.windowAddress);
            else
                root.services.wm.focusWindow(root.windowAddress);
        }
        root.windowActivated();
    }

    background: Rectangle {
        radius: Looks.radius.medium
        color: root.down
            ? Looks.colors.bg2Active
            : (root.hovered ? Looks.colors.bg2Hover : ColorUtils.transparentize(Looks.colors.bg2))

        Behavior on color {
            ColorFade {}
        }
    }

    contentItem: ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.padding
        spacing: 5

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.preferredHeight: 32 // with or without the close button
            spacing: 8

            WAppIcon {
                Layout.leftMargin: 4
                Layout.alignment: Qt.AlignVCenter
                iconName: root.windowAppId
                implicitSize: 16
                tryCustomIcon: false
            }

            WText {
                Layout.fillWidth: true
                Layout.preferredWidth: 0 // a long title must not widen the thumbnail
                Layout.alignment: Qt.AlignVCenter
                text: root.windowTitle
                elide: Text.ElideRight
                font.pixelSize: Looks.font.pixelSize.large
                font.weight: Looks.font.weight.thin
                color: Looks.colors.fg1
            }

            CloseButton {
                visible: root.hovered // until then the title has the room
                Layout.leftMargin: 4
                radius: Looks.radius.small
                onClicked: root.closeWindow()
            }
        }

        Rectangle {
            id: thumbnail

            // Until the first picture arrives, and for a window that gives none
            readonly property bool pictured: (livePreviewLoader.item as ScreencopyView)?.hasContent ?? false

            visible: !root.compact
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 4
            Layout.topMargin: 0
            implicitWidth: pictured ? Math.max(livePreviewLoader.implicitWidth, 120) : root.previewWidthConstraint
            implicitHeight: pictured ? Math.max(livePreviewLoader.implicitHeight, 80) : root.previewHeightConstraint
            radius: Looks.radius.small
            color: Looks.colors.bg0Base
            clip: true

            Loader {
                id: livePreviewLoader

                anchors.centerIn: parent
                active: root.showing && !root.compact && Boolean(root.toplevel?.wayland) && root.toplevel.pictured !== false
                sourceComponent: ScreencopyView {
                    captureSource: root.toplevel.wayland
                    live: Boolean(root.services?.wm?.liveWindows)
                    paintCursor: false
                    constraintSize: Qt.size(root.previewWidthConstraint, root.previewHeightConstraint)
                }
            }

            Column {
                visible: !thumbnail.pictured
                anchors.centerIn: parent
                spacing: 6

                WAppIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    iconName: root.windowAppId
                    implicitSize: 32
                    tryCustomIcon: false
                }

                WText {
                    visible: root.isMinimized
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.services.i18n.tr("Minimized")
                    color: Looks.colors.subfg
                    font.pixelSize: Looks.font.pixelSize.normal
                }
            }
        }
    }
}
