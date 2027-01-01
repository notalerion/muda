// Adapted from end-4/dots-hyprland (modules/waffle/taskView/TaskViewWindow.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.pieces
import "../../../styles/windows"

WMouseAreaButton {
    id: winCard

    required property var services
    required property var toplevel
    required property size previewSize
    property bool panelVisible: true
    property bool droppable: false

    signal activateRequested()

    readonly property OverviewWindow win: OverviewWindow {
        services: winCard.services
        window: winCard.toplevel
    }

    readonly property string displayTitle: Looks.titleOf(winCard.toplevel)
    readonly property real titleBarImplicitHeight: 40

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
            duration: Motion.time(200)
            easing.type: Easing.OutExpo
        }
    }

    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

    onClicked: event => {
        if (event.button === Qt.LeftButton) {
            winCard.activateRequested();
        } else if (event.button === Qt.MiddleButton) {
            winCard.win.close();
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
                iconName: winCard.win.appId
                services: winCard.services
                implicitSize: 16
                tryCustomIcon: false
            }

            WText {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                elide: Text.ElideRight
                text: winCard.displayTitle
                color: winCard.win.minimized ? Looks.colors.subfg : Looks.colors.fg
                font.pixelSize: Looks.font.pixelSize.large
                font.weight: Looks.font.weight.regular
            }

            WText {
                visible: winCard.win.minimized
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
                onClicked: winCard.win.close()
            }
        }

        WindowFace {
            id: face

            Layout.fillWidth: true
            Layout.fillHeight: true
            color: face.hasContent ? "transparent" : Looks.colors.bg1
            radius: face.hasContent ? 0 : Looks.radius.large
            opacity: winCard.win.minimized ? 0.72 : 1.0
            services: winCard.services
            window: winCard.toplevel
            appId: winCard.win.appId
            title: winCard.displayTitle
            shown: winCard.panelVisible
            corner: winCard.radius - 1
            iconSize: 40
            edge: 24
        }
    }

    Loader {
        id: windowMenuLoader

        active: false

        sourceComponent: WMenu {
            downDirection: true
            onClosed: windowMenuLoader.active = false

            Action {
                icon.name: winCard.win.pinned ? "checkmark" : ""
                text: winCard.services.i18n.tr("Show this window on all desktops")
                onTriggered: winCard.win.pin()
            }

            Action {
                icon.name: winCard.win.programPinned ? "checkmark" : ""
                text: winCard.services.i18n.tr("Show windows from this app on all desktops")
                onTriggered: winCard.win.pinProgram()
            }

            Action {
                icon.name: ""
                text: winCard.win.minimized
                    ? winCard.services.i18n.tr("Restore")
                    : winCard.services.i18n.tr("Minimize")
                onTriggered: winCard.win.minimizeOrRestore()
            }

            Action {
                icon.name: "dismiss"
                text: winCard.services.i18n.tr("Close")
                onTriggered: winCard.win.close()
            }
        }
    }
}
