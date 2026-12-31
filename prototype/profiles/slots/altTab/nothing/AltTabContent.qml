// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/clip/Clip.qml (panel, number, white choice, keys below). MRU ordering, address-backed selection,
// stationary pointer guard, responsive multi-row grid, and dot-matrix chrome.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

Item {
    id: contentRoot

    required property var services
    required property GlyphTheme theme
    property string screenName: ""
    property bool panelVisible: true
    property int initialStep: 1
    property bool initialAltHeld: false

    property alias openProgress: motion.progress

    signal closeRequested()
    signal closed()

    readonly property var switcher: contentRoot.services.switcher

    readonly property bool portrait: contentRoot.width < contentRoot.height
    readonly property int outerMarginX: Math.max(20, Math.round(contentRoot.width * 0.04))
    readonly property int outerMarginY: Math.max(24, Math.round(contentRoot.height * 0.06))
    readonly property int panePaddingX: contentRoot.portrait ? 24 : 34
    readonly property int panePaddingY: 30
    readonly property int tileSpacing: contentRoot.portrait ? 14 : 18
    readonly property int previewHeight: Math.round(
        Math.max(108, Math.min(contentRoot.height * 0.22, contentRoot.width * (contentRoot.portrait ? 0.24 : 0.18)))
    )
    readonly property int headerHeight: 56
    readonly property int minPreviewWidth: contentRoot.portrait ? 156 : 180
    readonly property int maxPreviewWidth: Math.round(contentRoot.previewHeight * 1.82)

    readonly property int maxInnerWidth: Math.max(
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

    readonly property var arrangedRows: contentRoot.panelVisible ? contentRoot.switcher.rows({
        spacing: contentRoot.tileSpacing,
        room: contentRoot.maxInnerWidth,
        header: contentRoot.headerHeight,
        preview: contentRoot.previewHeight,
        minWidth: contentRoot.minPreviewWidth,
        maxWidth: contentRoot.maxPreviewWidth
    }) : []
    readonly property size rowsSize: contentRoot.switcher.sizeOf(contentRoot.arrangedRows, contentRoot.tileSpacing)

    function tr(text: string): string {
        return contentRoot.services?.i18n ? contentRoot.services.i18n.tr(text) : text;
    }

    function ensureSelectedRowVisible(): void {
        const rows = contentRoot.arrangedRows;
        for (let r = 0; r < rows.length; r++) {
            for (let c = 0; c < rows[r].length; c++) {
                if (rows[r][c].flatIndex === contentRoot.switcher.index) {
                    const step = contentRoot.headerHeight + contentRoot.previewHeight + contentRoot.tileSpacing;
                    const top = r * step - rowsView.topMargin;
                    const bottom = (r + 1) * step - contentRoot.tileSpacing + rowsView.bottomMargin - rowsView.height;
                    rowsView.contentY = Math.min(top, Math.max(bottom, rowsView.contentY));
                    return;
                }
            }
        }
    }

    function open(stepDir: int, holdAltModifier: bool): void {
        rowsView.contentY = 0;
        contentRoot.switcher.begin(contentRoot.screenName, stepDir, holdAltModifier);
        Motion.services = contentRoot.services;
        motion.open();
        contentRoot.forceActiveFocus();
    }

    function close(): void {
        contentRoot.switcher.altHeld = false;
        motion.close();
    }

    focus: true

    Component.onCompleted: {
        if (contentRoot.panelVisible)
            contentRoot.open(contentRoot.initialStep, contentRoot.initialAltHeld);
    }

    readonly property var viKeys: ({ [Qt.Key_H]: Qt.Key_Left, [Qt.Key_J]: Qt.Key_Down, [Qt.Key_K]: Qt.Key_Up, [Qt.Key_L]: Qt.Key_Right })

    onPanelVisibleChanged: {
        if (!contentRoot.panelVisible)
            contentRoot.switcher.end(contentRoot.screenName);
    }
    Component.onDestruction: contentRoot.services?.switcher?.end(contentRoot.screenName)

    Keys.onPressed: event => event.accepted = contentRoot.switcher.press(contentRoot.viKeys[event.key] ?? event.key, event.modifiers, event.isAutoRepeat, contentRoot.arrangedRows)
    Keys.onReleased: event => event.accepted = contentRoot.switcher.release(event.key, event.isAutoRepeat)

    Connections {
        target: contentRoot.panelVisible ? contentRoot.switcher : null

        function onStepped(): void {
            contentRoot.ensureSelectedRowVisible();
        }
    }

    PanelMotion {
        id: motion

        onClosed: contentRoot.closed()
    }

    HoverHandler {
        id: rootPointerTracker

        onPointChanged: contentRoot.switcher.pointerAt(rootPointerTracker.point.position.x, rootPointerTracker.point.position.y)
    }

    // Subtle monochrome scrim; clicking outside dismisses.
    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
        opacity: motion.fade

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
        opacity: motion.fade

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

                                services: contentRoot.services
                                theme: contentRoot.theme
                                toplevel: tileCard.modelData.win
                                panelVisible: contentRoot.panelVisible
                                pointerEnabled: contentRoot.switcher.pointerMoved
                                selected: contentRoot.switcher.isChosen(tileCard.address, tileCard.modelData.flatIndex)
                                cardWidth: Number(tileCard.modelData.cardWidth) || 220
                                cardHeight: Number(tileCard.modelData.cardHeight) || 176
                                headerHeight: contentRoot.headerHeight

                                onHoveredChanged: {
                                    if (tileCard.hovered)
                                        contentRoot.switcher.hover(tileCard.modelData.flatIndex);
                                }
                                onActivateRequested: contentRoot.switcher.pick(tileCard.address, Number(tileCard.modelData.flatIndex))
                                onCloseWindowRequested: contentRoot.switcher.closeWindow(tileCard.address, Number(tileCard.modelData.flatIndex))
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
