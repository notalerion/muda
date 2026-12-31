// Adapted from end-4/dots-hyprland (modules/waffle/taskView/TaskViewWorkspace.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.pieces
import "../../../styles/windows"

WMouseAreaButton {
    id: wsCard

    required property OverviewDesktop desk
    readonly property OverviewContent view: wsCard.desk.view
    readonly property var services: wsCard.view.services
    property real wallpaperHeight: 124
    property real cardWidth: 244

    function openMenu(): void {
        desktopMenuLoader.active = true;
        (desktopMenuLoader.item as WMenu)?.popup();
    }

    function edit(): void {
        nameEdit.edit(wsCard.desk.name || wsCard.services.i18n.tr("Desktop %1").arg(wsCard.desk.number));
    }

    readonly property string wallpaperSource: String(wsCard.services?.wallpaper?.currentStill ?? wsCard.services?.wallpaper?.current ?? "")

    height: ListView.view ? ListView.view.height : 164
    implicitWidth: wsCard.cardWidth

    colBackground: ColorUtils.transparentize(Looks.colors.bg2, (wsCard.desk.shown || wsCard.desk.droppable) ? 0 : 1)

    scale: wsCard.containsPress ? 0.95 : 1

    Behavior on scale {
        NumberAnimation {
            duration: Motion.time(250)
            easing.type: Easing.OutExpo
        }
    }

    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

    ColumnLayout {
        anchors {
            fill: parent
            leftMargin: 10
            rightMargin: 10
            topMargin: 6
            bottomMargin: 10
        }
        spacing: 6

        Item {
            Layout.fillWidth: true
            implicitHeight: 24

            WText {
                id: nameText

                anchors {
                    left: parent.left
                    right: closeDesktop.visible ? closeDesktop.left : parent.right
                    verticalCenter: parent.verticalCenter
                }
                visible: !nameEdit.visible
                horizontalAlignment: Text.AlignLeft
                elide: Text.ElideRight
                font.pixelSize: Looks.font.pixelSize.large
                text: wsCard.desk.newWorkspace
                    ? wsCard.services.i18n.tr("New desktop")
                    : (wsCard.desk.name || wsCard.services.i18n.tr("Desktop %1").arg(wsCard.desk.number)) + (wsCard.desk.screenLabel ? ` · ${wsCard.desk.screenLabel}` : "")

                // A click on the name writes a new one, as in Windows
                MouseArea {
                    enabled: !wsCard.desk.newWorkspace
                    width: Math.min(parent.implicitWidth, parent.width)
                    height: parent.height
                    cursorShape: enabled ? Qt.IBeamCursor : Qt.ArrowCursor
                    onClicked: wsCard.edit()
                }
            }

            NameEdit {
                id: nameEdit

                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                color: Looks.colors.fg
                selectionColor: Looks.colors.accent
                font: nameText.font
                onRenamed: name => wsCard.desk.rename(name)

                Rectangle {
                    anchors {
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                        bottomMargin: -2
                    }
                    height: 2
                    color: Looks.colors.accent
                }

                HoverHandler {
                    cursorShape: Qt.IBeamCursor
                }
            }

            CloseButton {
                id: closeDesktop

                anchors {
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                visible: wsCard.desk.canClose && !nameEdit.visible && (wsCard.containsMouse || hovered)
                implicitWidth: 24
                implicitHeight: 24
                radius: Looks.radius.medium
                onClicked: wsCard.desk.close()
            }
        }

        Rectangle {
            id: wsBg

            Layout.fillHeight: true
            Layout.fillWidth: true
            implicitHeight: wsCard.wallpaperHeight
            color: Looks.colors.bg1
            radius: Looks.radius.medium
            clip: true
            border.width: wsCard.desk.newWorkspace ? 1 : 0
            border.color: Looks.colors.bg2Border

            Loader {
                anchors.fill: parent
                active: !wsCard.desk.newWorkspace

                sourceComponent: Item {
                    id: previewContainer

                    StyledImage {
                        anchors.fill: parent
                        visible: wsCard.view.panelVisible && wsCard.wallpaperSource.length > 0
                        asynchronous: true
                        cache: false
                        source: wsCard.view.panelVisible ? wsCard.wallpaperSource : ""
                        sourceSize: Qt.size(Math.max(1, Math.round(wsBg.width)), Math.max(1, Math.round(wsBg.height)))
                        fillMode: Image.PreserveAspectCrop
                    }

                    Repeater {
                        model: ScriptModel {
                            objectProp: "address"
                            values: wsCard.desk.windows
                        }

                        delegate: WindowOnDesktop {
                            id: miniWin

                            required property var modelData

                            window: miniWin.modelData
                            stage: wsBg
                            usualScreen: Qt.size(wsCard.view.screenWidth, wsCard.view.screenHeight)
                            smallest: Qt.size(18, 12)
                            shown: wsCard.view.panelVisible
                            live: Boolean(wsCard.services?.wm?.liveWindows)

                            Rectangle {
                                anchors.fill: parent
                                visible: !miniWin.hasContent
                                radius: 2
                                color: Looks.colors.bg2
                                border {
                                    width: 1
                                    color: Looks.colors.bg2Border
                                }

                                WAppIcon {
                                    anchors.centerIn: parent
                                    iconName: String(miniWin.modelData?.appId ?? "")
                                    services: wsCard.services
                                    implicitSize: Math.min(24, Math.round(parent.height * 0.6))
                                    tryCustomIcon: false
                                }
                            }
                        }
                    }
                }
            }

            Loader {
                anchors.centerIn: parent
                active: wsCard.desk.newWorkspace

                sourceComponent: FluentIcon {
                    icon: "add"
                    implicitSize: 16
                    color: Looks.colors.fg
                }
            }

            Rectangle {
                z: 2
                visible: wsCard.desk.droppable
                anchors.fill: parent
                color: Looks.colors.accent
                opacity: 0.2
            }
        }
    }

    WFadeLoader {
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: parent.bottom
        }
        shown: wsCard.desk.shown

        sourceComponent: Rectangle {
            implicitWidth: 32
            implicitHeight: 3
            color: Looks.colors.accent
            radius: height / 2
        }
    }

    Loader {
        id: desktopMenuLoader

        active: false

        sourceComponent: WMenu {
            onClosed: desktopMenuLoader.active = false

            Action {
                icon.name: ""
                text: wsCard.services.i18n.tr("Rename")
                onTriggered: wsCard.edit()
            }

            Action {
                enabled: wsCard.desk.canClose
                icon.name: "dismiss"
                text: wsCard.services.i18n.tr("Close")
                onTriggered: wsCard.desk.close()
            }
        }
    }
}
