// Adapted from end-4/dots-hyprland (modules/waffle/taskView/TaskViewWorkspace.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../../styles/windows"

WMouseAreaButton {
    id: wsCard

    required property var services
    required property int workspace
    property bool panelVisible: true
    property bool isActiveWorkspace: false
    property bool newWorkspace: false
    property bool droppable: false
    property real screenWidth: 1920
    property real screenHeight: 1080
    property var workspaceToplevels: []
    property real wallpaperHeight: 124
    property real cardWidth: 244

    readonly property real safeScreenHeight: Math.max(1, wsCard.screenHeight)
    readonly property string wallpaperSource: String(wsCard.services?.wallpaper?.current ?? "")

    height: ListView.view ? ListView.view.height : 164
    implicitWidth: wsCard.cardWidth

    colBackground: ColorUtils.transparentize(Looks.colors.bg2, (wsCard.isActiveWorkspace || wsCard.droppable) ? 0 : 1)

    scale: wsCard.containsPress ? 0.95 : 1

    Behavior on scale {
        NumberAnimation {
            duration: 250
            easing.type: Easing.OutExpo
        }
    }

    ColumnLayout {
        anchors {
            fill: parent
            leftMargin: 12
            rightMargin: 12
            topMargin: 9
            bottomMargin: 8
        }
        spacing: 8

        WText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignLeft
            elide: Text.ElideRight
            text: wsCard.newWorkspace
                ? wsCard.services.i18n.tr("New desktop")
                : wsCard.services.i18n.tr("Desktop %1").arg(wsCard.workspace)
        }

        Rectangle {
            id: wsBg

            Layout.fillHeight: true
            Layout.fillWidth: true
            implicitHeight: wsCard.wallpaperHeight
            color: Looks.colors.bg1
            radius: Looks.radius.medium
            clip: true

            Loader {
                anchors.fill: parent
                active: !wsCard.newWorkspace

                sourceComponent: Item {
                    id: previewContainer

                    StyledImage {
                        anchors.fill: parent
                        visible: wsCard.panelVisible && wsCard.wallpaperSource.length > 0
                        asynchronous: true
                        cache: true
                        source: wsCard.panelVisible ? wsCard.wallpaperSource : ""
                        sourceSize: Qt.size(Math.max(1, Math.round(wsBg.width)), Math.max(1, Math.round(wsBg.height)))
                        fillMode: Image.PreserveAspectCrop
                    }

                    Repeater {
                        model: ScriptModel {
                            objectProp: "address"
                            values: wsCard.workspaceToplevels
                        }

                        delegate: Item {
                            id: miniWin

                            required property var modelData

                            readonly property ShellScreen winScreen: {
                                const monName = String(miniWin.modelData?.monitor ?? "");
                                if (monName !== "") {
                                    const screens = Quickshell.screens;
                                    for (let i = 0; i < screens.length; i++) {
                                        if (screens[i].name === monName)
                                            return screens[i];
                                    }
                                }
                                return null;
                            }
                            readonly property real monX: miniWin.winScreen ? miniWin.winScreen.x : 0
                            readonly property real monY: miniWin.winScreen ? miniWin.winScreen.y : 0
                            readonly property real monW: Math.max(1, miniWin.winScreen ? miniWin.winScreen.width : wsCard.screenWidth)
                            readonly property real monH: Math.max(1, miniWin.winScreen ? miniWin.winScreen.height : wsCard.safeScreenHeight)
                            readonly property real monScale: Math.min(wsBg.width / miniWin.monW, wsBg.height / miniWin.monH)

                            x: Math.round(((Number(miniWin.modelData?.x) || 0) - miniWin.monX) * miniWin.monScale)
                            y: Math.round(((Number(miniWin.modelData?.y) || 0) - miniWin.monY) * miniWin.monScale)
                            width: Math.max(18, Math.round((Number(miniWin.modelData?.width) || 320) * miniWin.monScale))
                            height: Math.max(12, Math.round((Number(miniWin.modelData?.height) || 200) * miniWin.monScale))

                            Loader {
                                id: miniCopy

                                anchors.fill: parent
                                active: wsCard.panelVisible && wsCard.visible && Boolean(miniWin.modelData?.wayland)

                                sourceComponent: ScreencopyView {
                                    captureSource: miniWin.modelData.wayland
                                    live: wsCard.panelVisible && wsCard.visible
                                    constraintSize: Qt.size(Math.max(1, miniWin.width), Math.max(1, miniWin.height))
                                }
                            }

                            Rectangle {
                                anchors.fill: parent
                                visible: !Boolean((miniCopy.item as ScreencopyView)?.hasContent)
                                radius: 2
                                color: Looks.colors.bg2
                                border {
                                    width: 1
                                    color: Looks.colors.bg2Border
                                }
                            }
                        }
                    }
                }
            }

            Loader {
                anchors.centerIn: parent
                active: wsCard.newWorkspace

                sourceComponent: FluentIcon {
                    icon: "add"
                    implicitSize: 16
                    color: Looks.colors.fg
                }
            }

            Rectangle {
                z: 2
                visible: wsCard.droppable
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
        shown: wsCard.isActiveWorkspace

        sourceComponent: Rectangle {
            implicitWidth: 32
            implicitHeight: 3
            color: Looks.colors.accent
            radius: height / 2
        }
    }
}
