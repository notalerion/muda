// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.pieces as Pieces

Pieces.SwitcherCard {
    id: card

    readonly property string displayTitle: Looks.titleOf(card.toplevel)

    Rectangle {
        id: cardBg

        anchors.fill: parent
        radius: Looks.radius.large
        color: card.hovered ? Looks.colors.bg2Base : Looks.colors.bg1Base

        // Selection ring, apart from the card
        Rectangle {
            visible: card.selected
            anchors.fill: parent
            anchors.margins: -10
            radius: cardBg.radius + 4
            color: "transparent"
            border.width: 4
            border.color: Looks.colors.accent
        }

        Behavior on color {
            ColorFade {}
        }
    }

    ColumnLayout {
        z: 1
        anchors {
            fill: parent
        }
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: card.headerHeight
            Layout.leftMargin: 12
            Layout.rightMargin: 8
            spacing: 8

            WAppIcon {
                Layout.alignment: Qt.AlignVCenter
                iconName: card.appId
                services: card.services
                implicitSize: 16
                tryCustomIcon: false
            }

            WText {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                elide: Text.ElideRight
                text: card.displayTitle
                color: card.isMinimized && !card.selected ? Looks.colors.subfg : Looks.colors.fg
                font.pixelSize: Looks.font.pixelSize.normal
                font.weight: Looks.font.weight.regular
            }

            Rectangle {
                visible: card.isMinimized && !closeBtn.visible
                Layout.alignment: Qt.AlignVCenter
                radius: Looks.radius.small
                color: Looks.colors.bg1
                implicitWidth: minLabel.implicitWidth + 8
                implicitHeight: 18

                WText {
                    id: minLabel

                    anchors.centerIn: parent
                    text: card.services.i18n.tr("Minimized")
                    color: Looks.colors.subfg
                    font.pixelSize: 11
                }
            }

            CloseButton {
                id: closeBtn

                visible: card.hovered
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 26
                implicitHeight: 26
                radius: Looks.radius.medium
                onClicked: card.closeWindow()
            }
        }

        WindowFace {
            id: face

            Layout.fillWidth: true
            Layout.fillHeight: true
            color: Looks.colors.bg0Base
            opacity: card.isMinimized ? 0.78 : 1.0
            services: card.services
            window: card.toplevel
            appId: card.appId
            title: card.displayTitle
            shown: card.panelVisible
            corner: cardBg.radius
            fitted: card.fitted(Qt.size(face.width, face.height))
        }
    }
}
