// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/clip/Clip.qml (`Entry`): the chosen one is white
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Wayland
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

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
        radius: Theme.corner(28)
        color: card.selected ? Theme.fg : card.hovered ? Theme.s3 : Theme.tile("panels")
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
                margins: 8
                topMargin: 0
            }
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: card.headerHeight
                Layout.leftMargin: 4
                Layout.rightMargin: 4
                spacing: 8

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 36
                    implicitHeight: 36
                    radius: 18
                    color: card.selected ? (Theme.light ? Theme.s1 : Theme.ink) : Theme.s3

                    AppSign {
                        anchors.centerIn: parent
                        width: 22
                        height: 22
                        names: [card.appId]
                        active: card.panelVisible
                    }
                }

                Text {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    text: card.displayTitle
                    color: card.selected ? Theme.ink : card.isMinimized ? Theme.grey : Theme.fg
                    font {
                        family: card.theme.fonts.ui
                        pixelSize: 15
                        weight: Font.Medium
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
                    implicitWidth: 28
                    implicitHeight: 28
                    radius: 14
                    color: closeMa.containsMouse ? Theme.red : card.selected ? "transparent" : Theme.s2

                    Icon {
                        anchors.centerIn: parent
                        text: "\u{F0156}"
                        font.pixelSize: 16
                        color: closeMa.containsMouse ? Theme.on(Theme.red) : card.selected ? Theme.ink : Theme.fg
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
                    radius: 20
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
                        live: Boolean(card.services?.wm?.liveWindows) && card.panelVisible && card.visible
                        constraintSize: Qt.size(previewViewport.fittedWidth, previewViewport.fittedHeight)
                    }
                }

                Item {
                    anchors.fill: parent
                    visible: !Boolean((livePreview.item as ScreencopyView)?.hasContent)

                    Column {
                        anchors.centerIn: parent
                        spacing: 8

                        AppSign {
                            anchors.horizontalCenter: parent.horizontalCenter
                            names: [card.appId]
                            active: card.panelVisible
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
