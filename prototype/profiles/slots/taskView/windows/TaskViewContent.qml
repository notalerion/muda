// Adapted from end-4/dots-hyprland (modules/waffle/taskView/TaskViewContent.qml & window-layout.js), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import qs.pieces
import "../../../styles/windows"

OverviewContent {
    id: contentRoot

    // Sizes as parts of the screen, measured on a capture of Windows 11 (README.md)
    padding: Math.max(16, Math.round(contentRoot.width * 0.1))
    spacing: contentRoot.width < 1400 ? 24 : 36
    // As large as on Windows, smaller when the rows would not fit
    maxWindowHeight: {
        const room = contentRoot.height - wsBorder.implicitHeight - 16 - 2 * contentRoot.spacing;
        for (let h = 265; h > 110; h -= 10) {
            if (contentRoot.arrange(h).length * (h + 42 + contentRoot.spacing) - contentRoot.spacing <= room)
                return h;
        }
        return 110;
    }
    readonly property real thumbWidth: contentRoot.screenWidth >= contentRoot.screenHeight
        ? Math.max(200, Math.min(320, Math.round(contentRoot.screenWidth * 0.163)))
        : Math.round(contentRoot.thumbHeight * contentRoot.screenWidth / contentRoot.screenHeight)
    readonly property real thumbHeight: contentRoot.screenWidth >= contentRoot.screenHeight
        ? Math.round(contentRoot.thumbWidth * contentRoot.screenHeight / contentRoot.screenWidth)
        : 200
    maxWindowWidth: Math.min(738, contentRoot.room)
    motion: way
    onOpening: windowListView.contentY = 0

    PanelMotion {
        id: way
    }

    // Blurred wallpaper instead of the live windows. Blurred at an eighth of the size, so it costs little.
    Rectangle {
        anchors.fill: parent
        opacity: way.fade
        color: Looks.colors.bg0Base

        Item {
            visible: contentRoot.panelVisible
            width: parent.width / 8
            height: parent.height / 8
            scale: 8
            transformOrigin: Item.TopLeft
            clip: true

            Image {
                id: backdrop

                anchors.fill: parent
                visible: false
                asynchronous: true
                cache: false
                source: contentRoot.panelVisible ? String(contentRoot.services?.wallpaper?.currentStill ?? contentRoot.services?.wallpaper?.current ?? "") : ""
                sourceSize.height: 240
                fillMode: Image.PreserveAspectCrop
            }

            MultiEffect {
                anchors.fill: parent
                visible: contentRoot.panelVisible && backdrop.status === Image.Ready
                source: backdrop
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 1
                blurMax: 16
            }
        }

        Rectangle {
            anchors.fill: parent
            color: ColorUtils.transparentize(Looks.colors.bg0Base, 0.92)
        }
    }

    WText {
        z: 1
        anchors {
            horizontalCenter: parent.horizontalCenter
            verticalCenter: parent.verticalCenter
            verticalCenterOffset: -(wsBorder.implicitHeight + 16) / 2
        }
        visible: contentRoot.visibleToplevels.length === 0
        opacity: way.fade
        text: contentRoot.services.i18n.tr("No open windows on this desktop")
        color: Looks.colors.subfg
        font.pixelSize: Looks.font.pixelSize.larger
    }

    WListView {
        id: windowListView

        z: contentRoot.openProgress >= 0.99 ? 2 : 1
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            topMargin: Math.max(0, (contentRoot.height - (wsBorder.implicitHeight + 16) - height) / 2)
        }
        spacing: contentRoot.spacing
        topMargin: contentRoot.spacing
        bottomMargin: contentRoot.spacing
        leftMargin: contentRoot.padding
        rightMargin: contentRoot.padding
        height: Math.min(contentHeight + topMargin + bottomMargin, Math.max(120, contentRoot.height - (wsBorder.implicitHeight + 16)))
        interactive: (height < contentHeight) && !contentRoot.draggingWindow
        clip: contentRoot.openProgress > 0.99 && !contentRoot.draggingWindow

        model: contentRoot.arrangedToplevels.length

        MouseArea {
            z: -1
            anchors.fill: parent
            onClicked: contentRoot.closeRequested()
        }

        delegate: RowLayout {
            id: clientRow

            required property int index

            spacing: contentRoot.spacing
            anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined

            Repeater {
                model: ScriptModel {
                    objectProp: "address"
                    values: contentRoot.arrangedToplevels[clientRow.index] ?? []
                }

                delegate: Item {
                    id: clientGridArea

                    required property int index
                    required property var modelData

                    readonly property size scaledSize: contentRoot.scaleWindow(clientGridArea.modelData, contentRoot.maxWindowHeight)

                    implicitWidth: Math.max(138, Math.round(scaledSize.width))
                    implicitHeight: Math.round(scaledSize.height) + windowItem.titleBarImplicitHeight

                    TaskViewWindow {
                        id: windowItem

                        z: windowItem.Drag.active ? 2 : 1
                        opacity: way.running ? way.fade : 1
                        services: contentRoot.services
                        toplevel: clientGridArea.modelData
                        panelVisible: contentRoot.panelVisible
                        previewSize: clientGridArea.scaledSize
                        droppable: contentRoot.hoveredWorkspace !== null
                        x: dragHandler.active ? dragHandler.xAxis.activeValue : 0
                        y: dragHandler.active ? dragHandler.yAxis.activeValue : 0

                        Drag.active: dragHandler.active
                        Drag.hotSpot.x: windowItem.width / 2
                        Drag.hotSpot.y: windowItem.height / 2

                        CarryHandler {
                            id: dragHandler

                            onActiveChanged: contentRoot.draggingWindow = dragHandler.active
                            onDropped: at => contentRoot.dropWindow(windowItem.toplevel, at)
                        }

                        onActivateRequested: contentRoot.enterWindow(windowItem.toplevel)
                    }
                }
            }
        }
    }

    // Which screens: only with more than one
    Row {
        z: 3
        visible: contentRoot.overview.manyScreens
        opacity: contentRoot.openProgress
        anchors {
            top: parent.top
            right: parent.right
            margins: 16
        }
        spacing: 4

        Repeater {
            model: [["current", contentRoot.services.i18n.tr("This screen")], ["all", contentRoot.services.i18n.tr("All screens")]]

            WMouseAreaButton {
                id: scope

                required property var modelData
                readonly property bool chosen: (scope.modelData[0] === "all") === contentRoot.overview.allScreens

                implicitWidth: scopeText.implicitWidth + 24
                implicitHeight: 32
                radius: Looks.radius.medium
                colBackground: ColorUtils.transparentize(Looks.colors.bg2, scope.chosen ? 0 : 1)
                onClicked: contentRoot.overview.showScreens(scope.modelData[0])

                WText {
                    id: scopeText

                    anchors.centerIn: parent
                    text: scope.modelData[1]
                    font.pixelSize: Looks.font.pixelSize.large
                }

                Rectangle {
                    visible: scope.chosen
                    anchors {
                        horizontalCenter: parent.horizontalCenter
                        bottom: parent.bottom
                    }
                    width: 16
                    height: 3
                    radius: 1.5
                    color: Looks.colors.accent
                }
            }
        }
    }

    Rectangle {
        id: wsBorder

        z: contentRoot.openProgress >= 0.99 ? 1 : 2
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: 8
            rightMargin: 8
            bottomMargin: 8
        }
        transform: Translate {
            y: (1 - contentRoot.openProgress) * (wsBorder.implicitHeight + 16)
        }
        border {
            color: Looks.colors.bg2Border
            width: 1
        }
        radius: Looks.radius.large
        color: "transparent"
        implicitHeight: wsBg.implicitHeight + border.width * 2

        Rectangle {
            id: wsBg

            anchors {
                fill: parent
                margins: wsBorder.border.width
            }
            radius: Math.max(0, wsBorder.radius - wsBorder.border.width)
            color: Looks.colors.bgPanelFooterBackground
            implicitHeight: contentRoot.thumbHeight + 56

            WListView {
                id: workspaceListView

                anchors {
                    top: parent.top
                    bottom: parent.bottom
                    horizontalCenter: parent.horizontalCenter
                    topMargin: 5
                    bottomMargin: 5
                }
                flickableDirection: Flickable.HorizontalFlick
                orientation: ListView.Horizontal
                interactive: contentWidth + leftMargin + rightMargin > wsBg.width
                width: Math.min(contentWidth + leftMargin + rightMargin, wsBg.width)
                leftMargin: 5
                rightMargin: 5
                clip: true
                spacing: 4

                model: IndexModel {
                    id: workspaceIndexModel

                    count: contentRoot.workspaceSlotCount
                }

                delegate: TaskViewWorkspace {
                    id: workspaceItem

                    required property int index

                    services: contentRoot.services
                    panelVisible: contentRoot.panelVisible
                    readonly property var desktop: contentRoot.desktops[workspaceItem.index] ?? null

                    workspace: workspaceItem.desktop?.id ?? 0
                    number: workspaceItem.desktop?.number ?? 0
                    name: workspaceItem.desktop?.name ?? ""
                    screenLabel: contentRoot.overview.allScreens && !workspaceItem.newWorkspace ? workspaceItem.desktop?.screen ?? "" : ""
                    canClose: !contentRoot.overview.isLast(workspaceItem.desktop, contentRoot.desktops)
                    onCloseRequested: contentRoot.services.wm.closeDesktop(workspaceItem.workspace, workspaceItem.desktop?.screen ?? contentRoot.screenName)
                    onRenamed: name => contentRoot.services.wm.renameDesktop(workspaceItem.workspace, name)
                    isActiveWorkspace: contentRoot.overview.isShown(workspaceItem.desktop)
                    newWorkspace: workspaceItem.index >= contentRoot.desktops.length
                    droppable: contentRoot.hoveredWorkspace === workspaceItem
                    screenWidth: contentRoot.screenWidth
                    screenHeight: contentRoot.screenHeight
                    cardWidth: {
                        const count = Math.max(1, workspaceIndexModel.count);
                        const avail = Math.max(132, wsBg.width - 10 - (count - 1) * 4);
                        return Math.max(132, Math.min(contentRoot.thumbWidth + 20, Math.floor(avail / count)));
                    }
                    workspaceToplevels: workspaceItem.newWorkspace ? [] : contentRoot.overview.windowsOn(workspaceItem.workspace)

                    z: deskDrag.active ? 5 : 0
                    transform: Translate {
                        x: deskDrag.active ? deskDrag.xAxis.activeValue : 0
                        y: deskDrag.active ? deskDrag.yAxis.activeValue : 0
                    }

                    // A whole desktop to another screen: beyond the edge, or onto a desktop of that screen
                    CarryHandler {
                        id: deskDrag

                        enabled: contentRoot.overview.manyScreens && !workspaceItem.newWorkspace
                        onDropped: at => contentRoot.dropDesktop(workspaceItem.desktop, at, workspaceListView)
                    }

                    DropArea {
                        anchors.fill: parent
                        onEntered: contentRoot.hoveredWorkspace = workspaceItem
                        onExited: contentRoot.leaveDesktop(workspaceItem)
                    }

                    onClicked: event => {
                        if (event.button !== Qt.LeftButton) {
                            if (event.button === Qt.RightButton && !workspaceItem.newWorkspace)
                                workspaceItem.openMenu();
                            return;
                        }
                        contentRoot.enterDesktop(workspaceItem.desktop);
                    }
                }
            }
        }
    }
}
