// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/clip/Clip.qml (panel, number, white choice, keys below). MRU ordering, address-backed selection,
// stationary pointer guard, responsive multi-row grid, and dot-matrix chrome.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.pieces
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

SwitcherContent {
    id: contentRoot

    required property GlyphTheme theme

    readonly property bool portrait: contentRoot.width < contentRoot.height
    readonly property int outerMarginX: Math.max(20, Math.round(contentRoot.width * 0.04))
    readonly property int outerMarginY: Math.max(24, Math.round(contentRoot.height * 0.06))
    readonly property int panePaddingX: contentRoot.portrait ? 24 : 34
    readonly property int panePaddingY: 30
    tileSpacing: contentRoot.portrait ? 14 : 18
    previewHeight: Math.round(
        Math.max(108, Math.min(contentRoot.height * 0.22, contentRoot.width * (contentRoot.portrait ? 0.24 : 0.18)))
    )
    headerHeight: 56
    minPreviewWidth: contentRoot.portrait ? 156 : 180
    maxPreviewWidth: Math.round(contentRoot.previewHeight * 1.82)

    maxInnerWidth: Math.max(
        240,
        Math.min(
            Math.round(contentRoot.width * (contentRoot.portrait ? 0.90 : 0.78)),
            contentRoot.width - contentRoot.outerMarginX * 2 - contentRoot.panePaddingX * 2
        )
    )
    readonly property int maxInnerHeight: Math.max(
        180,
        contentRoot.height - contentRoot.outerMarginY * 2 - 140
    )

    motion: way
    list: rowsView
    otherKeys: ({ [Qt.Key_H]: Qt.Key_Left, [Qt.Key_J]: Qt.Key_Down, [Qt.Key_K]: Qt.Key_Up, [Qt.Key_L]: Qt.Key_Right })
    onOpening: Motion.services = contentRoot.services

    function tr(text: string): string {
        return contentRoot.services?.i18n ? contentRoot.services.i18n.tr(text) : text;
    }

    PanelMotion {
        id: way
    }

    // Subtle monochrome scrim; clicking outside dismisses.
    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
        opacity: way.fade

        MouseArea {
            anchors.fill: parent
            onClicked: contentRoot.closeRequested()
        }
    }

    // Centered Nothing floating switcher container
    Rectangle {
        id: switcherCard

        readonly property bool hasWindows: contentRoot.switcher.windows.length > 0
        readonly property int bodyWidth: hasWindows
            ? Math.max(320, contentRoot.rowsSize.width)
            : 300
        readonly property int bodyHeight: hasWindows
            ? Math.min(contentRoot.rowsSize.height + 16, contentRoot.maxInnerHeight)
            : 124

        anchors { centerIn: parent; verticalCenterOffset: 24 * (1 - contentRoot.openProgress) }
        width: Math.min(
            contentRoot.width - contentRoot.outerMarginX * 2,
            switcherCard.bodyWidth + contentRoot.panePaddingX * 2
        )
        height: Math.min(
            contentRoot.height - contentRoot.outerMarginY * 2,
            headerRow.height + 18 + switcherCard.bodyHeight + contentRoot.panePaddingY * 2
        )
        radius: Theme.corner(44)
        color: Theme.surf("panels")
        border { width: 1; color: Theme.rim("panels") }
        opacity: way.fade

        MouseArea {
            anchors.fill: parent
            onClicked: event => event.accepted = true
        }

        ColumnLayout {
            anchors {
                fill: parent
                leftMargin: contentRoot.panePaddingX
                rightMargin: contentRoot.panePaddingX
                topMargin: contentRoot.panePaddingY
                bottomMargin: contentRoot.panePaddingY
            }
            spacing: 18

            Item {
                id: headerRow

                Layout.fillWidth: true
                Layout.leftMargin: 8
                implicitHeight: 34

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 14

                    Num {
                        anchors.baseline: unit.baseline
                        text: contentRoot.switcher.windows.length
                        font.pixelSize: 34
                    }

                    Lb {
                        id: unit

                        text: contentRoot.switcher.windows.length === 1 ? contentRoot.tr("window") : contentRoot.tr("windows")
                    }
                }
            }

            // Empty state
            Item {
                visible: !switcherCard.hasWindows
                Layout.fillWidth: true
                Layout.fillHeight: true

                Column {
                    anchors.centerIn: parent
                    spacing: 10

                    Num {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "00"
                        color: Theme.grey
                    }

                    Lb {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: contentRoot.tr("no open windows")
                    }
                }
            }

            // Window rows viewport (virtualized ListView so off-screen rows are not built eagerly)
            ListView {
                id: rowsView

                visible: switcherCard.hasWindows
                Layout.fillWidth: true
                Layout.fillHeight: true
                topMargin: 8
                bottomMargin: 8
                spacing: contentRoot.tileSpacing
                interactive: contentHeight + topMargin + bottomMargin > height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: contentRoot.arrangedRows.length

                delegate: Item {
                    id: rowWrap

                    required property int index
                    readonly property var rowEntries: contentRoot.arrangedRows[rowWrap.index] ?? []

                    width: rowsView.width
                    height: contentRoot.headerHeight + contentRoot.previewHeight

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: contentRoot.tileSpacing

                        Repeater {
                            model: ScriptModel {
                                objectProp: "address"
                                values: rowWrap.rowEntries
                            }

                            delegate: AltTabCard {
                                id: tileCard

                                required property var modelData

                                content: contentRoot
                                entry: tileCard.modelData
                                theme: contentRoot.theme
                            }
                        }
                    }
                }
            }
        }

        Row {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: 28 }
            spacing: 34

            Repeater {
                model: [`tab ${contentRoot.tr("select")}`, `↵ ${contentRoot.tr("switch")}`, `del ${contentRoot.tr("close")}`, `esc ${contentRoot.tr("cancel")}`]

                Lb {
                    required property string modelData

                    text: modelData
                }
            }
        }
    }
}
