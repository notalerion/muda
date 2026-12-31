// SPDX-License-Identifier: GPL-3.0-or-later
// Windows 11 Snap Layout Picker flyout.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

Item {
    id: root

    required property var services
    property bool portrait: false
    property string activeWindowTitle: ""
    property string hoveredZone: ""

    property bool dragged: false
    property bool titled: !root.dragged
    property Item cellUnderDrag: null

    function dragTo(x: real, y: real): void {
        const at = root.mapToItem(layoutGrid, x, y);
        const thumb = layoutGrid.childAt(at.x, at.y);
        const inThumb = thumb ? layoutGrid.mapToItem(thumb, at.x, at.y) : null;
        root.cellUnderDrag = thumb ? thumb.childAt(inThumb.x, inThumb.y) : null;
        root.hoveredZone = String(root.cellUnderDrag?.modelData?.zone ?? "");
    }

    function dragEnd(): void {
        root.cellUnderDrag = null;
        root.hoveredZone = "";
    }

    signal zoneSelected(zone: string)
    signal closeRequested()

    readonly property var landscapeLayouts: [
        {
            name: "50 / 50",
            cells: [
                { zone: "left", x: 0.0, y: 0.0, w: 0.5, h: 1.0 },
                { zone: "right", x: 0.5, y: 0.0, w: 0.5, h: 1.0 }
            ]
        },
        {
            name: "65 / 35",
            cells: [
                { zone: "left-65", x: 0.0, y: 0.0, w: 0.65, h: 1.0 },
                { zone: "right-35", x: 0.65, y: 0.0, w: 0.35, h: 1.0 }
            ]
        },
        {
            name: "Thirds",
            cells: [
                { zone: "third-left", x: 0.0, y: 0.0, w: 0.333, h: 1.0 },
                { zone: "third-center", x: 0.333, y: 0.0, w: 0.334, h: 1.0 },
                { zone: "third-right", x: 0.667, y: 0.0, w: 0.333, h: 1.0 }
            ]
        },
        {
            name: "Half + Quarters",
            cells: [
                { zone: "left", x: 0.0, y: 0.0, w: 0.5, h: 1.0 },
                { zone: "top-right", x: 0.5, y: 0.0, w: 0.5, h: 0.5 },
                { zone: "bottom-right", x: 0.5, y: 0.5, w: 0.5, h: 0.5 }
            ]
        },
        {
            name: "Quarters",
            cells: [
                { zone: "top-left", x: 0.0, y: 0.0, w: 0.5, h: 0.5 },
                { zone: "top-right", x: 0.5, y: 0.0, w: 0.5, h: 0.5 },
                { zone: "bottom-left", x: 0.0, y: 0.5, w: 0.5, h: 0.5 },
                { zone: "bottom-right", x: 0.5, y: 0.5, w: 0.5, h: 0.5 }
            ]
        },
        {
            name: "25 / 50 / 25",
            cells: [
                { zone: "quarter-25-left", x: 0.0, y: 0.0, w: 0.25, h: 1.0 },
                { zone: "center-50", x: 0.25, y: 0.0, w: 0.50, h: 1.0 },
                { zone: "quarter-25-right", x: 0.75, y: 0.0, w: 0.25, h: 1.0 }
            ]
        }
    ]

    readonly property var portraitLayouts: [
        {
            name: "50 / 50",
            cells: [
                { zone: "top", x: 0.0, y: 0.0, w: 1.0, h: 0.5 },
                { zone: "bottom", x: 0.0, y: 0.5, w: 1.0, h: 0.5 }
            ]
        },
        {
            name: "65 / 35",
            cells: [
                { zone: "top-65", x: 0.0, y: 0.0, w: 1.0, h: 0.65 },
                { zone: "bottom-35", x: 0.0, y: 0.65, w: 1.0, h: 0.35 }
            ]
        },
        {
            name: "Thirds",
            cells: [
                { zone: "vthird-top", x: 0.0, y: 0.0, w: 1.0, h: 0.333 },
                { zone: "vthird-middle", x: 0.0, y: 0.333, w: 1.0, h: 0.334 },
                { zone: "vthird-bottom", x: 0.0, y: 0.667, w: 1.0, h: 0.333 }
            ]
        },
        {
            name: "Quarters",
            cells: [
                { zone: "top-left", x: 0.0, y: 0.0, w: 0.5, h: 0.5 },
                { zone: "top-right", x: 0.5, y: 0.0, w: 0.5, h: 0.5 },
                { zone: "bottom-left", x: 0.0, y: 0.5, w: 0.5, h: 0.5 },
                { zone: "bottom-right", x: 0.5, y: 0.5, w: 0.5, h: 0.5 }
            ]
        },
        {
            name: "Side by Side",
            cells: [
                { zone: "left", x: 0.0, y: 0.0, w: 0.5, h: 1.0 },
                { zone: "right", x: 0.5, y: 0.0, w: 0.5, h: 1.0 }
            ]
        },
        {
            name: "Maximize",
            cells: [
                { zone: "maximize", x: 0.0, y: 0.0, w: 1.0, h: 1.0 }
            ]
        }
    ]

    readonly property var layouts: root.portrait ? root.portraitLayouts : root.landscapeLayouts
    readonly property real thumbW: root.portrait ? 74 : 108
    readonly property real thumbH: root.portrait ? 96 : 64
    readonly property int gridColumns: root.dragged ? root.layouts.length : 3

    implicitWidth: card.implicitWidth
    implicitHeight: card.implicitHeight

    focus: true
    Keys.onEscapePressed: root.closeRequested()

    WAmbientShadow {
        target: card
    }

    Rectangle {
        id: card

        anchors.fill: parent
        implicitWidth: contentCol.implicitWidth + 28
        implicitHeight: contentCol.implicitHeight + 24
        radius: Looks.radius.large
        color: Looks.colors.bg1Base
        border.width: 1
        border.color: Looks.colors.bg0Border

        ColumnLayout {
            id: contentCol

            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 12
            anchors.bottomMargin: 12
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                visible: root.titled
                spacing: 8

                WText {
                    Layout.fillWidth: true
                    text: root.activeWindowTitle !== ""
                        ? `${root.services?.i18n ? root.services.i18n.tr("Snap layout") : "Snap layout"} · ${root.activeWindowTitle}`
                        : (root.services?.i18n ? root.services.i18n.tr("Snap layout") : "Snap layout")
                    font.pixelSize: Looks.font.pixelSize.normal
                    font.weight: Looks.font.weight.regular
                    color: Looks.colors.subfg
                    elide: Text.ElideRight
                }

                WBorderlessButton {
                    implicitWidth: 24
                    implicitHeight: 24
                    onClicked: root.closeRequested()

                    contentItem: FluentIcon {
                        icon: "dismiss"
                        implicitSize: 12
                    }
                }
            }

            GridLayout {
                id: layoutGrid

                columns: root.gridColumns
                rowSpacing: 12
                columnSpacing: 12

                Repeater {
                    model: root.layouts

                    delegate: Item {
                        id: layoutThumb

                        required property var modelData
                        required property int index

                        implicitWidth: root.thumbW
                        implicitHeight: root.thumbH

                        Repeater {
                            model: layoutThumb.modelData.cells

                            delegate: Rectangle {
                                id: cellRect

                                required property var modelData

                                readonly property real cellGap: 3
                                readonly property bool cellHovered: cellMouse.containsMouse || root.cellUnderDrag === cellRect

                                x: Math.round(cellRect.modelData.x * layoutThumb.implicitWidth) + (cellRect.modelData.x > 0 ? cellGap / 2 : 0)
                                y: Math.round(cellRect.modelData.y * layoutThumb.implicitHeight) + (cellRect.modelData.y > 0 ? cellGap / 2 : 0)
                                width: Math.max(8, Math.round(cellRect.modelData.w * layoutThumb.implicitWidth)
                                    - (cellRect.modelData.x > 0 ? cellGap / 2 : 0)
                                    - (cellRect.modelData.x + cellRect.modelData.w < 0.99 ? cellGap / 2 : 0))
                                height: Math.max(8, Math.round(cellRect.modelData.h * layoutThumb.implicitHeight)
                                    - (cellRect.modelData.y > 0 ? cellGap / 2 : 0)
                                    - (cellRect.modelData.y + cellRect.modelData.h < 0.99 ? cellGap / 2 : 0))
                                radius: 4
                                color: cellRect.cellHovered
                                    ? Looks.colors.accent
                                    : (Looks.dark ? Looks.colors.bg2 : Looks.colors.bgPanelBody)
                                border.width: 1
                                border.color: cellRect.cellHovered
                                    ? Looks.colors.accentHover
                                    : (Looks.dark ? Looks.colors.bg2Border : Looks.colors.bg0Border)

                                Behavior on color {
                                    animation: Looks.transition.color.createObject(cellRect)
                                }

                                MouseArea {
                                    id: cellMouse

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: root.hoveredZone = String(cellRect.modelData.zone ?? "")
                                    onExited: {
                                        if (root.hoveredZone === String(cellRect.modelData.zone ?? ""))
                                            root.hoveredZone = "";
                                    }
                                    onClicked: root.zoneSelected(String(cellRect.modelData.zone ?? ""))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
