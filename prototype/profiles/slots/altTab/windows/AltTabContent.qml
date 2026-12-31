// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.pieces as Pieces
import "../../../styles/windows"

Pieces.SwitcherContent {
    id: contentRoot

    property real availableWidth: 1920
    property real availableHeight: 1080

    readonly property real hostW: contentRoot.availableWidth > 0 ? contentRoot.availableWidth : Math.max(340, contentRoot.width)
    readonly property real hostH: contentRoot.availableHeight > 0 ? contentRoot.availableHeight : Math.max(240, contentRoot.height)
    readonly property int outerMarginX: Math.max(24, Math.round(contentRoot.hostW * 0.04))
    readonly property int outerMarginY: Math.max(28, Math.round(contentRoot.hostH * 0.06))
    readonly property int panePadding: 60
    tileSpacing: 24
    previewHeight: Math.round(Math.max(120, Math.min(contentRoot.hostH * 0.24, contentRoot.hostW * 0.2)))
    headerHeight: 42
    minPreviewWidth: 164
    maxPreviewWidth: Math.round(contentRoot.previewHeight * 1.86)

    maxInnerWidth: Math.max(
        240,
        Math.min(Math.round(contentRoot.hostW * 0.735), contentRoot.hostW - contentRoot.outerMarginX * 2 - contentRoot.panePadding * 2)
    )
    readonly property int maxInnerHeight: Math.max(
        190,
        contentRoot.hostH - contentRoot.outerMarginY * 2 - contentRoot.panePadding * 2
    )
    readonly property int cardWindowWidth: Math.ceil(switcherPane.implicitWidth) + 32
    readonly property int cardWindowHeight: Math.ceil(switcherPane.implicitHeight) + 32

    motion: way
    list: rowsView

    PanelMotion {
        id: way
    }

    MouseArea {
        anchors.fill: parent
        onClicked: contentRoot.closeRequested()
    }

    WPane {
        id: switcherPane

        anchors.centerIn: parent
        radius: Looks.radius.large
        color: Looks.colors.bgPanelFooterBackground
        borderColor: Looks.colors.bg2Border
        opacity: way.fade
        scale: 0.96 + 0.04 * contentRoot.openProgress

        contentItem: Item {
            id: paneBody

            readonly property bool hasWindows: contentRoot.switcher.windows.length > 0

            implicitWidth: paneBody.hasWindows
                ? contentRoot.rowsSize.width + contentRoot.panePadding * 2
                : 300
            implicitHeight: paneBody.hasWindows
                ? Math.min(contentRoot.rowsSize.height, contentRoot.maxInnerHeight) + contentRoot.panePadding * 2
                : 108

            MouseArea {
                anchors.fill: parent
                onClicked: event => event.accepted = true
            }

            Column {
                anchors.centerIn: parent
                visible: !paneBody.hasWindows
                spacing: 8

                FluentIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    icon: "desktop"
                    implicitSize: 24
                    color: Looks.colors.subfg
                }

                WText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: contentRoot.services.i18n.tr("No open windows")
                    color: Looks.colors.subfg
                    font.pixelSize: Looks.font.pixelSize.large
                }
            }

            // Not a ListView: the bar reserves its space after opening, the cards shrink, and a list keeps the old positions
            StyledFlickable {
                id: rowsView

                visible: paneBody.hasWindows
                anchors {
                    fill: parent
                    // Room for the ring around the selected card
                    margins: contentRoot.panePadding - 12
                }
                topMargin: 12
                bottomMargin: 12
                contentWidth: width
                contentHeight: rowsColumn.implicitHeight
                interactive: contentHeight + topMargin + bottomMargin > height
                clip: interactive
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: rowsColumn

                    width: rowsView.width
                    spacing: contentRoot.tileSpacing

                    Repeater {
                        model: contentRoot.arrangedRows.length

                        delegate: Row {
                            id: rowItem

                            required property int index

                            readonly property var rowEntries: contentRoot.arrangedRows[rowItem.index] ?? []

                            anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
                            spacing: contentRoot.tileSpacing

                            Repeater {
                                model: ScriptModel {
                                    objectProp: "address"
                                    values: rowItem.rowEntries
                                }

                                delegate: AltTabCard {
                                    id: tileCard

                                    required property var modelData

                                    content: contentRoot
                                    entry: tileCard.modelData
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
