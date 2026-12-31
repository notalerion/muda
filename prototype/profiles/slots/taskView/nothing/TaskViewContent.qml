// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/{clip/Clip,launcher/Launcher}.qml (numbers, chips, white choice): window overview, drag-to-workspace,
// and bottom dot-matrix workspace dock.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.pieces
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

OverviewContent {
    id: contentRoot

    required property GlyphTheme theme

    readonly property bool portrait: contentRoot.width < contentRoot.height
    readonly property int topBarHeight: 48
    readonly property int dockHeight: contentRoot.portrait ? 142 : 162

    padding: Math.min(44, Math.max(16, Math.round(contentRoot.width * 0.035)))
    spacing: contentRoot.portrait ? 14 : 20
    maxWindowHeight: Math.min(280, Math.max(140, Math.round((contentRoot.height - contentRoot.topBarHeight - contentRoot.dockHeight - 72) * 0.46)))
    maxWindowWidth: Math.min(660, contentRoot.room)
    smallestWindow: Qt.size(150, 96)
    motion: way
    list: windowListView

    function tr(text: string): string {
        return contentRoot.services?.i18n ? contentRoot.services.i18n.tr(text) : text;
    }

    PanelMotion {
        id: way
    }

    // Solid monochrome Nothing scrim (no heavy blur)
    Rectangle {
        anchors.fill: parent
        opacity: way.fade
        color: contentRoot.theme.fade(contentRoot.theme.bg, contentRoot.theme.light ? 0.93 : 0.94)
    }

    // Top monochrome header bar
    RowLayout {
        id: topHeader

        z: 3
        opacity: way.fade
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            topMargin: 16
            leftMargin: contentRoot.padding
            rightMargin: contentRoot.padding
        }
        height: contentRoot.topBarHeight
        spacing: 12

        Num {
            Layout.alignment: Qt.AlignVCenter
            text: contentRoot.desktops.find(d => contentRoot.overview.isShown(d))?.number ?? 1
            font.pixelSize: 44
        }

        Lb {
            Layout.alignment: Qt.AlignVCenter
            text: `${contentRoot.tr("desktop")} · ${contentRoot.visibleToplevels.length === 1 ? contentRoot.tr("1 window") : `${contentRoot.visibleToplevels.length} ${contentRoot.tr("windows")}`}`
        }

        Item {
            Layout.fillWidth: true
        }

        Chip {
            Layout.alignment: Qt.AlignVCenter
            visible: contentRoot.overview.manyScreens
            text: contentRoot.tr("all screens")
            on: contentRoot.overview.allScreens
            onTapped: contentRoot.overview.showScreens(contentRoot.overview.allScreens ? "current" : "all")
        }

        Chip {
            Layout.alignment: Qt.AlignVCenter
            text: `esc ${contentRoot.tr("close")}`
            onTapped: contentRoot.closeRequested()
        }
    }

    // Empty desktop state
    Column {
        z: 1
        anchors {
            horizontalCenter: parent.horizontalCenter
            verticalCenter: parent.verticalCenter
            verticalCenterOffset: -(contentRoot.dockHeight - contentRoot.topBarHeight) / 2
        }
        visible: contentRoot.visibleToplevels.length === 0
        opacity: way.fade
        spacing: 12

        Num {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "00"
            font.pixelSize: 96
            color: Theme.grey
        }

        Lb {
            anchors.horizontalCenter: parent.horizontalCenter
            text: contentRoot.tr("no open windows")
        }
    }

    // Window grid overview
    ListView {
        id: windowListView

        readonly property real availableH: Math.max(
            120,
            contentRoot.height - contentRoot.topBarHeight - contentRoot.dockHeight - 48
        )

        z: contentRoot.openProgress >= 0.99 ? 2 : 1
        anchors {
            left: parent.left
            right: parent.right
            top: topHeader.bottom
            topMargin: Math.max(8, Math.round((windowListView.availableH - windowListView.height) / 2))
        }
        spacing: contentRoot.spacing
        topMargin: 16
        bottomMargin: 16
        leftMargin: contentRoot.padding
        rightMargin: contentRoot.padding
        height: Math.min(contentHeight + topMargin + bottomMargin, windowListView.availableH)
        interactive: (height < contentHeight) && !contentRoot.draggingWindow
        clip: contentRoot.openProgress > 0.99 && !contentRoot.draggingWindow
        boundsBehavior: Flickable.StopAtBounds

        model: contentRoot.arrangedToplevels.length

        delegate: RowLayout {
            id: clientRow

            required property int index

            spacing: contentRoot.spacing
            anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined

            Repeater {
                model: KeyedRows {
                    objectProp: "address"
                    rows: contentRoot.arrangedToplevels[clientRow.index] ?? []
                }

                delegate: Item {
                    id: clientGridArea

                    required property int index
                    required property var modelData

                    readonly property size scaledSize: contentRoot.scaleWindow(clientGridArea.modelData, contentRoot.maxWindowHeight)

                    implicitWidth: Math.max(150, Math.round(scaledSize.width))
                    implicitHeight: Math.round(scaledSize.height) + windowItem.headerHeight

                    GlyphWindowCard {
                        id: windowItem

                        z: windowItem.Drag.active ? 3 : 1
                        opacity: way.running ? way.fade : 1
                        services: contentRoot.services
                        theme: contentRoot.theme
                        toplevel: clientGridArea.modelData
                        panelVisible: contentRoot.panelVisible
                        selected: contentRoot.isChosen(clientGridArea.modelData)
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

    // Bottom floating workspace dock
    Rectangle {
        id: wsDock

        z: contentRoot.openProgress >= 0.99 ? 1 : 2
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: Math.max(12, Math.round(contentRoot.padding * 0.6))
            rightMargin: Math.max(12, Math.round(contentRoot.padding * 0.6))
            bottomMargin: 16
        }
        transform: Translate {
            y: (1 - contentRoot.openProgress) * (wsDock.height + 32)
        }
        height: contentRoot.dockHeight
        radius: Theme.corner(44)
        color: Theme.surf("panels")
        border { width: 1; color: Theme.rim("panels") }

        MouseArea {
            anchors.fill: parent
            onClicked: event => event.accepted = true
        }

        ListView {
            id: workspaceListView

            anchors {
                top: parent.top
                bottom: parent.bottom
                horizontalCenter: parent.horizontalCenter
                topMargin: 16
                bottomMargin: 16
            }
            flickableDirection: Flickable.HorizontalFlick
            orientation: ListView.Horizontal
            interactive: contentWidth + leftMargin + rightMargin > wsDock.width - 16
            width: Math.min(contentWidth + leftMargin + rightMargin, wsDock.width - 16)
            leftMargin: 8
            rightMargin: 8
            clip: true
            spacing: 10
            boundsBehavior: Flickable.StopAtBounds

            model: KeyedRows {
                objectProp: "id"
                rows: contentRoot.slots
            }

            delegate: TaskViewWorkspace {
                id: workspaceItem

                required property var modelData

                desk: OverviewDesktop {
                    view: contentRoot
                    slot: workspaceItem.modelData
                }
                theme: contentRoot.theme

                cardHeight: workspaceListView.height
                cardWidth: {
                    const count = Math.max(1, contentRoot.workspaceSlotCount);
                    const avail = Math.max(124, wsDock.width - 32 - (count - 1) * 10);
                    return Math.max(124, Math.min(220, Math.floor(avail / count)));
                }

                z: deskDrag.active ? 5 : 0
                transform: Translate {
                    x: deskDrag.active ? deskDrag.xAxis.activeValue : 0
                    y: deskDrag.active ? deskDrag.yAxis.activeValue : 0
                }

                // A whole desktop to another screen: beyond the edge, or onto a desktop of that screen
                CarryHandler {
                    id: deskDrag

                    enabled: contentRoot.overview.manyScreens && !workspaceItem.desk.newWorkspace
                    onDropped: at => contentRoot.dropDesktop(workspaceItem.desk.desktop, at, workspaceListView)
                }

                DropArea {
                    anchors.fill: parent
                    onEntered: contentRoot.hoveredWorkspace = workspaceItem.desk
                    onExited: contentRoot.leaveDesktop(workspaceItem.desk)
                }

                onClicked: contentRoot.enterDesktop(workspaceItem.desk.desktop)
            }
        }
    }
}
