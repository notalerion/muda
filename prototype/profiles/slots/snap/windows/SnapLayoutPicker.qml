// SPDX-License-Identifier: GPL-3.0-or-later
// Windows 11 Snap Layout Picker flyout.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"
import "Zones.js" as Zones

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
        root.hoveredZone = String(root.cellUnderDrag?.modelData ?? "");
    }

    signal zoneSelected(zone: string)
    signal closeRequested()

    readonly property var layouts: root.portrait ? Zones.PORTRAIT : Zones.LANDSCAPE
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
                            model: layoutThumb.modelData

                            delegate: Rectangle {
                                id: cellRect

                                required property string modelData
                                readonly property rect place: Zones.rect(cellRect.modelData, root.thumbW, root.thumbH, 0, 3)
                                readonly property bool cellHovered: cellMouse.containsMouse || root.cellUnderDrag === cellRect

                                x: cellRect.place.x
                                y: cellRect.place.y
                                width: cellRect.place.width
                                height: cellRect.place.height
                                radius: Looks.radius.medium
                                color: cellRect.cellHovered
                                    ? Looks.colors.accent
                                    : (Looks.dark ? Looks.colors.bg2 : Looks.colors.bgPanelBody)
                                border.width: 1
                                border.color: cellRect.cellHovered
                                    ? Looks.colors.accentHover
                                    : (Looks.dark ? Looks.colors.bg2Border : Looks.colors.bg0Border)

                                Behavior on color {
                                    ColorFade {}
                                }

                                MouseArea {
                                    id: cellMouse

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: root.hoveredZone = cellRect.modelData
                                    onExited: {
                                        if (root.hoveredZone === cellRect.modelData)
                                            root.hoveredZone = "";
                                    }
                                    onClicked: root.zoneSelected(cellRect.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
