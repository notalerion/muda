// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/clip/Clip.qml (`Entry`): the chosen one is white
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.pieces
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

SwitcherCard {
    id: card

    required property GlyphTheme theme
    readonly property string displayTitle: {
        const fn = card.services?.apps?.identity;
        if (fn && card.appId !== "") {
            const idObj = fn(card.appId);
            if (idObj?.name && (card.title === "" || (Boolean(idObj.overridden) && card.title.toLowerCase() === card.appId.toLowerCase())))
                return String(idObj.name);
        }
        return card.title || card.appId || (card.services?.i18n ? card.services.i18n.tr("Window") : "Window");
    }

    cursorShape: Qt.PointingHandCursor

    Rectangle {
        anchors.fill: parent
        radius: Theme.corner(28)
        color: card.selected ? Theme.fg : card.hovered ? Theme.s3 : Theme.tile("panels")
        clip: true

        ColumnLayout {
            z: 1
            anchors {
                fill: parent
                margins: 8
                topMargin: 0
            }
            spacing: 0

            WindowHead {
                Layout.preferredHeight: card.headerHeight
                title: card.displayTitle
                appId: card.appId
                lit: card.selected
                minimized: card.isMinimized
                closes: card.hovered || card.selected
                active: card.panelVisible
                onCloseRequested: card.closeWindow()
            }

            Item {
                id: previewViewport

                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                readonly property size fitted: card.fitted(Qt.size(previewViewport.width - 8, previewViewport.height - 8))

                Rectangle {
                    anchors.fill: parent
                    radius: 20
                    color: card.theme.bg
                    opacity: card.isMinimized ? 0.72 : 1.0
                }

                WindowPicture {
                    id: livePreview

                    anchors.centerIn: parent
                    width: previewViewport.fitted.width
                    height: previewViewport.fitted.height
                    window: card.toplevel
                    shown: card.panelVisible
                    live: Boolean(card.services?.wm?.liveWindows)
                }

                Item {
                    anchors.fill: parent
                    visible: !livePreview.hasContent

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
