// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph window card inside Alt+Tab: monochrome tile, crisp 2px active ring,
// single Nothing red focus dot, live ScreencopyView preview.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Wayland
import "../../../styles/nothing"

Item {
    id: card

    required property var services
    required property GlyphTheme theme
    required property var toplevel
    property bool panelVisible: true
    property bool selected: false
    property bool pointerEnabled: true
    property int cardWidth: 240
    property int cardHeight: 180
    property int headerHeight: 40

    readonly property bool hovered: card.pointerEnabled && hoverHandler.hovered
    readonly property string address: String(card.toplevel?.address ?? "")
    readonly property string title: String(card.toplevel?.title ?? "")
    readonly property string appId: String(card.toplevel?.appId ?? "")
    readonly property string displayTitle: {
        const fn = card.services?.apps?.identity;
        if (fn && card.appId !== "") {
            const idObj = fn(card.appId);
            if (idObj?.name && (card.title === "" || (Boolean(idObj.overridden) && card.title.toLowerCase() === card.appId.toLowerCase())))
                return String(idObj.name);
        }
        return card.title || card.appId || (card.services?.i18n ? card.services.i18n.tr("Window") : "Window");
    }
    readonly property bool isMinimized: Boolean(card.toplevel?.isMinimized)
    readonly property var waylandToplevel: card.toplevel?.wayland ?? null
    readonly property real winWidth: Number(card.toplevel?.width) > 0 ? Number(card.toplevel.width) : 240
    readonly property real winHeight: Number(card.toplevel?.height) > 0 ? Number(card.toplevel.height) : 150

    signal activateRequested()
    signal closeWindowRequested()

    implicitWidth: card.cardWidth
    implicitHeight: card.cardHeight
    width: card.cardWidth
    height: card.cardHeight

    HoverHandler {
        id: hoverHandler
    }

    Rectangle {
        id: cardFrame

        anchors.fill: parent
        radius: 18
        color: card.selected ? card.theme.s2 : (card.hovered ? card.theme.s2 : card.theme.bg)
        border {
            width: card.selected ? 2 : 1
            color: card.selected ? card.theme.fg : (card.hovered ? card.theme.mute : card.theme.s3)
        }
        clip: true

        MouseArea {
            z: 0
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onClicked: event => {
                if (event.button === Qt.LeftButton) {
                    card.activateRequested();
                } else if (event.button === Qt.MiddleButton) {
                    card.closeWindowRequested();
                    event.accepted = true;
                }
            }
        }

        ColumnLayout {
            z: 1
            anchors {
                fill: parent
                margins: 2
            }
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: card.headerHeight - 2
                Layout.leftMargin: 10
                Layout.rightMargin: 8
                spacing: 8

                // Single Nothing red live focus dot on the selected card only
                Rectangle {
                    visible: card.selected
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 6
                    implicitHeight: 6
                    radius: 3
                    color: card.theme.accent
                }

                GlyphAppIcon {
                    Layout.alignment: Qt.AlignVCenter
                    services: card.services
                    iconName: card.appId
                    plateColor: card.theme.s1
                    borderColor: card.theme.s3
                    badgeSize: 22
                }

                Text {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    text: card.displayTitle
                    color: card.isMinimized && !card.selected ? card.theme.grey : card.theme.fg
                    font {
                        family: card.theme.fonts.ui
                        pixelSize: 13
                        weight: card.selected ? Font.Medium : Font.Normal
                    }
                }

                Rectangle {
                    visible: card.isMinimized && !closeBtn.visible
                    Layout.alignment: Qt.AlignVCenter
                    radius: 8
                    color: card.theme.s1
                    border {
                        width: 1
                        color: card.theme.s3
                    }
                    implicitWidth: minTxt.implicitWidth + 10
                    implicitHeight: 18

                    GlyphLabel {
                        id: minTxt

                        anchors.centerIn: parent
                        text: card.services?.i18n ? card.services.i18n.tr("min") : "min"
                        px: 9
                        color: card.theme.grey
                    }
                }

                Rectangle {
                    id: closeBtn

                    visible: card.hovered || card.selected
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 22
                    implicitHeight: 22
                    radius: 11
                    color: closeMa.containsMouse ? card.theme.fg : card.theme.s1
                    border {
                        width: 1
                        color: closeMa.containsMouse ? card.theme.fg : card.theme.s3
                    }

                    Text {
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: "×"
                        color: closeMa.containsMouse ? card.theme.ink : card.theme.fg
                        font {
                            family: card.theme.fonts.mono
                            pixelSize: 13
                        }
                    }

                    MouseArea {
                        id: closeMa

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: event => {
                            event.accepted = true;
                            card.closeWindowRequested();
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: card.theme.s3
            }

            Item {
                id: previewViewport

                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                readonly property real fitScale: Math.min(
                    Math.max(1, previewViewport.width - 8) / Math.max(1, card.winWidth),
                    Math.max(1, previewViewport.height - 8) / Math.max(1, card.winHeight)
                )
                readonly property int fittedWidth: Math.max(1, Math.round(card.winWidth * previewViewport.fitScale))
                readonly property int fittedHeight: Math.max(1, Math.round(card.winHeight * previewViewport.fitScale))

                Rectangle {
                    anchors.fill: parent
                    color: card.theme.bg
                    opacity: card.isMinimized ? 0.72 : 1.0
                }

                Loader {
                    id: livePreview

                    anchors.centerIn: parent
                    width: previewViewport.fittedWidth
                    height: previewViewport.fittedHeight
                    active: card.panelVisible && card.visible && card.waylandToplevel !== null

                    sourceComponent: ScreencopyView {
                        captureSource: card.waylandToplevel
                        live: card.panelVisible && card.visible
                        constraintSize: Qt.size(previewViewport.fittedWidth, previewViewport.fittedHeight)
                    }
                }

                Item {
                    anchors.fill: parent
                    visible: !Boolean((livePreview.item as ScreencopyView)?.hasContent)

                    Column {
                        anchors.centerIn: parent
                        spacing: 8

                        GlyphAppIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            services: card.services
                            iconName: card.appId
                            plateColor: card.theme.s1
                            borderColor: card.theme.s3
                            badgeSize: 42
                        }

                        GlyphLabel {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(implicitWidth, Math.max(60, previewViewport.width - 20))
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            text: card.displayTitle
                            px: 10
                            color: card.theme.grey
                        }
                    }
                }
            }
        }
    }
}
