// Adapted from end-4/dots-hyprland (modules/waffle/taskView/TaskViewWindow.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Wayland
import "../../../styles/windows"

WMouseAreaButton {
    id: winCard

    required property var services
    required property var toplevel
    required property size previewSize
    property bool panelVisible: true
    property bool droppable: false

    signal activateRequested()

    readonly property string address: String(winCard.toplevel?.address ?? "")
    readonly property string title: String(winCard.toplevel?.title ?? "")
    readonly property string appId: String(winCard.toplevel?.appId ?? "")
    readonly property string displayTitle: {
        const _rev = winCard.services?.apps?.identityRevision ?? 0;
        const apps = winCard.services?.apps;
        if (apps && typeof apps.formatTitle === "function" && winCard.appId !== "") {
            const formatted = String(apps.formatTitle(winCard.appId, winCard.title) ?? "");
            if (formatted !== "")
                return formatted;
        }
        void _rev;
        const mappedName = String(winCard.toplevel?.displayName ?? "");
        if (mappedName !== "" && (winCard.title === "" || winCard.title.toLowerCase() === winCard.appId.toLowerCase()))
            return mappedName;
        return winCard.title || mappedName || winCard.appId || winCard.services.i18n.tr("Window");
    }
    readonly property bool isMinimized: Boolean(winCard.toplevel?.isMinimized)
    readonly property bool isFloating: Boolean(winCard.toplevel?.floating)
    readonly property bool isPinned: Boolean(winCard.toplevel?.pinned)
    readonly property var waylandToplevel: winCard.toplevel?.wayland ?? null
    readonly property real titleBarImplicitHeight: 40

    function closeWindow(): void {
        if (winCard.address !== "")
            winCard.services.wm.closeWindow(winCard.address);
    }

    color: winCard.Drag.active
        ? ColorUtils.transparentize(Looks.colors.bg1Base, 1)
        : (Looks.dark ? (winCard.containsMouse ? "#454547" : "#39393B") : (winCard.containsMouse ? "#FFFFFF" : "#F3F6FB"))
    borderColor: ColorUtils.transparentize(Looks.colors.bg2Border, winCard.Drag.active ? 1 : 0)
    radius: Looks.radius.large
    clip: true

    implicitWidth: Math.max(Math.round(winCard.previewSize.width) + 2, 138)
    implicitHeight: Math.round(winCard.previewSize.height) + winCard.titleBarImplicitHeight + 2

    scale: (winCard.pressedButtons & Qt.LeftButton || winCard.Drag.active) ? (winCard.droppable ? 0.4 : 0.95) : 1

    Behavior on scale {
        NumberAnimation {
            duration: 200
            easing.type: Easing.OutExpo
        }
    }

    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

    onClicked: event => {
        if (event.button === Qt.LeftButton) {
            winCard.activateRequested();
        } else if (event.button === Qt.MiddleButton) {
            winCard.closeWindow();
            event.accepted = true;
        } else if (event.button === Qt.RightButton) {
            const menu = windowMenuLoader.item as WMenu;
            if (menu && menu.visible) {
                menu.close();
            } else {
                windowMenuLoader.active = true;
                (windowMenuLoader.item as WMenu)?.popup();
            }
        }
    }

    ColumnLayout {
        id: contentColumn

        z: 2
        anchors {
            fill: parent
            margins: 1
        }
        spacing: 0

        RowLayout {
            id: titleBar

            Layout.fillWidth: true
            Layout.preferredHeight: winCard.titleBarImplicitHeight
            Layout.leftMargin: 10
            Layout.rightMargin: 6
            opacity: winCard.Drag.active ? 0 : 1
            spacing: 8

            WAppIcon {
                Layout.alignment: Qt.AlignVCenter
                iconName: winCard.appId
                services: winCard.services
                implicitSize: 16
                tryCustomIcon: false
            }

            WText {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                elide: Text.ElideRight
                text: winCard.displayTitle
                color: winCard.isMinimized ? Looks.colors.subfg : Looks.colors.fg
                font.pixelSize: Looks.font.pixelSize.large
                font.weight: Looks.font.weight.regular
            }

            WText {
                visible: winCard.isMinimized
                Layout.alignment: Qt.AlignVCenter
                text: winCard.services.i18n.tr("Minimized")
                color: Looks.colors.subfg
                font.pixelSize: Looks.font.pixelSize.normal
            }

            CloseButton {
                opacity: winCard.containsMouse || hovered ? 1 : 0
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 28
                implicitHeight: 28
                radius: Looks.radius.medium
                onClicked: winCard.closeWindow()
            }
        }

        Item {
            id: previewArea

            readonly property bool hasPreview: Boolean((livePreview.item as ScreencopyView)?.hasContent)

            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitWidth: Math.round(winCard.previewSize.width)
            implicitHeight: Math.round(winCard.previewSize.height)
            opacity: winCard.isMinimized ? 0.72 : 1.0

            // Round bottom corners, as the card
            layer.enabled: winCard.panelVisible && winCard.visible && width > 0 && height > 0 && hasPreview
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: previewMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }

            Item {
                id: previewMask

                anchors.fill: parent
                visible: false
                layer.enabled: previewArea.layer.enabled

                Rectangle {
                    anchors.fill: parent
                    bottomLeftRadius: winCard.radius - 1
                    bottomRightRadius: winCard.radius - 1
                }
            }

            Loader {
                id: livePreview

                anchors.fill: parent
                active: winCard.panelVisible && winCard.visible && winCard.waylandToplevel !== null

                sourceComponent: ScreencopyView {
                    captureSource: winCard.waylandToplevel
                    live: Boolean(winCard.services?.wm?.liveWindows) && winCard.panelVisible && winCard.visible
                    constraintSize: Qt.size(Math.max(1, Math.round(previewArea.width)), Math.max(1, Math.round(previewArea.height)))
                }
            }

            Rectangle {
                anchors.fill: parent
                visible: !Boolean((livePreview.item as ScreencopyView)?.hasContent)
                color: Looks.colors.bg1
                radius: Math.max(0, Looks.radius.large)

                Column {
                    anchors.centerIn: parent
                    spacing: 8

                    WAppIcon {
                        tryCustomIcon: false
                        anchors.horizontalCenter: parent.horizontalCenter
                        iconName: winCard.appId
                        services: winCard.services
                        implicitSize: 40
                    }

                    WText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(implicitWidth, Math.max(80, previewArea.width - 24))
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: winCard.displayTitle
                        color: Looks.colors.subfg
                    }
                }
            }
        }
    }

    Loader {
        id: windowMenuLoader

        active: false

        sourceComponent: WMenu {
            downDirection: true
            onClosed: windowMenuLoader.active = false

            Action {
                icon.name: winCard.isPinned ? "checkmark" : ""
                text: winCard.services.i18n.tr("Show this window on all desktops")
                onTriggered: {
                    if (winCard.address !== "")
                        winCard.services.wm.pinWindow(winCard.address);
                }
            }

            Action {
                icon.name: winCard.services.wm.isProgramPinned?.(winCard.appId) ? "checkmark" : ""
                text: winCard.services.i18n.tr("Show windows from this app on all desktops")
                onTriggered: winCard.services.wm.pinProgram(winCard.address)
            }

            Action {
                icon.name: ""
                text: winCard.isMinimized
                    ? winCard.services.i18n.tr("Restore")
                    : winCard.services.i18n.tr("Minimize")
                onTriggered: {
                    if (winCard.address === "")
                        return;
                    if (winCard.isMinimized)
                        winCard.services.wm.restoreWindow(winCard.address);
                    else
                        winCard.services.wm.minimizeWindow(winCard.address);
                }
            }

            Action {
                icon.name: "dismiss"
                text: winCard.services.i18n.tr("Close")
                onTriggered: winCard.closeWindow()
            }
        }
    }
}
