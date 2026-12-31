// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import qs.pieces as Pieces
import "../../../styles/windows"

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
            ColorAnimation {
                duration: 80
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
            }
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

        Item {
            id: previewShell

            Layout.fillWidth: true
            Layout.fillHeight: true

            Rectangle {
                id: previewMask

                anchors.fill: parent
                bottomLeftRadius: cardBg.radius
                bottomRightRadius: cardBg.radius
                visible: false
                layer.enabled: previewViewport.layer.enabled
            }

            Rectangle {
                id: previewViewport

                readonly property bool hasPreview: livePreview.hasContent

                anchors.fill: parent
                color: Looks.colors.bg0Base
                clip: true
                opacity: card.isMinimized ? 0.78 : 1.0
                layer.enabled: card.panelVisible && card.visible && width > 0 && height > 0 && hasPreview
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: previewMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1
                }

                readonly property size fitted: card.fitted(Qt.size(previewViewport.width, previewViewport.height))

                Pieces.WindowPicture {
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

                        WAppIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            iconName: card.appId
                            services: card.services
                            implicitSize: 36
                            tryCustomIcon: false
                        }

                        WText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(implicitWidth, Math.max(80, previewViewport.width - 20))
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: card.displayTitle
                            color: Looks.colors.subfg
                        }
                    }
                }
            }
        }
    }
}
