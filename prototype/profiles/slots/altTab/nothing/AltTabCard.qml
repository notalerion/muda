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

            WindowFace {
                id: face

                Layout.fillWidth: true
                Layout.fillHeight: true
                ground.radius: 20
                ground.opacity: card.isMinimized ? 0.72 : 1.0
                services: card.services
                window: card.toplevel
                appId: card.appId
                title: card.displayTitle
                shown: card.panelVisible
                fitted: card.fitted(Qt.size(face.width - 8, face.height - 8))
            }
        }
    }
}
