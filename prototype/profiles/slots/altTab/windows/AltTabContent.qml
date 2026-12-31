// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../styles/windows"

Item {
    id: contentRoot

    required property var services
    property string screenName: ""
    property bool panelVisible: true
    property real availableWidth: 1920
    property real availableHeight: 1080
    property int initialStep: 1
    property bool initialAltHeld: false

    property alias openProgress: motion.progress

    readonly property var switcher: contentRoot.services.switcher

    signal closeRequested()
    signal closed()

    readonly property real hostW: contentRoot.availableWidth > 0 ? contentRoot.availableWidth : Math.max(340, contentRoot.width)
    readonly property real hostH: contentRoot.availableHeight > 0 ? contentRoot.availableHeight : Math.max(240, contentRoot.height)
    readonly property int outerMarginX: Math.max(24, Math.round(contentRoot.hostW * 0.04))
    readonly property int outerMarginY: Math.max(28, Math.round(contentRoot.hostH * 0.06))
    readonly property int panePadding: 60
    readonly property int tileSpacing: 24
    readonly property int previewHeight: Math.round(Math.max(120, Math.min(contentRoot.hostH * 0.24, contentRoot.hostW * 0.2)))
    readonly property int headerHeight: 42
    readonly property int minPreviewWidth: 164
    readonly property int maxPreviewWidth: Math.round(contentRoot.previewHeight * 1.86)

    readonly property int maxInnerWidth: Math.max(
        240,
        Math.min(Math.round(contentRoot.hostW * 0.735), contentRoot.hostW - contentRoot.outerMarginX * 2 - contentRoot.panePadding * 2)
    )
    readonly property int maxInnerHeight: Math.max(
        190,
        contentRoot.hostH - contentRoot.outerMarginY * 2 - contentRoot.panePadding * 2
    )
    readonly property int cardWindowWidth: Math.ceil(switcherPane.implicitWidth) + 32
    readonly property int cardWindowHeight: Math.ceil(switcherPane.implicitHeight) + 32

    readonly property var arrangedRows: contentRoot.panelVisible ? contentRoot.switcher.rows({
        spacing: contentRoot.tileSpacing,
        room: contentRoot.maxInnerWidth,
        header: contentRoot.headerHeight,
        preview: contentRoot.previewHeight,
        minWidth: contentRoot.minPreviewWidth,
        maxWidth: contentRoot.maxPreviewWidth
    }) : []
    readonly property size rowsSize: contentRoot.switcher.sizeOf(contentRoot.arrangedRows, contentRoot.tileSpacing)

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

    onPanelVisibleChanged: {
        if (!contentRoot.panelVisible)
            contentRoot.switcher.end(contentRoot.screenName);
    }
    Component.onDestruction: contentRoot.services?.switcher?.end(contentRoot.screenName)

    Keys.onPressed: event => event.accepted = contentRoot.switcher.press(event.key, event.modifiers, event.isAutoRepeat, contentRoot.arrangedRows)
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
        opacity: motion.fade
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

                                    services: contentRoot.services
                                    toplevel: tileCard.modelData.win
                                    panelVisible: contentRoot.panelVisible
                                    pointerEnabled: contentRoot.switcher.pointerMoved
                                    selected: contentRoot.switcher.isChosen(tileCard.address, tileCard.modelData.flatIndex)
                                    cardWidth: Number(tileCard.modelData.cardWidth) || 240
                                    cardHeight: Number(tileCard.modelData.cardHeight) || 186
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
        }
    }
}
