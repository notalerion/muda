// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Wayland
import "../../../styles/windows"

Item {
    id: card

    required property var services
    required property var toplevel
    property bool panelVisible: true
    property bool selected: false
    property bool pointerEnabled: true
    property int cardWidth: 248
    property int cardHeight: 186
    property int headerHeight: 32

    readonly property bool hovered: card.pointerEnabled && hoverHandler.hovered
    readonly property string address: String(card.toplevel?.address ?? "")
    readonly property string title: String(card.toplevel?.title ?? "")
    readonly property string appId: String(card.toplevel?.appId ?? "")
    readonly property string displayTitle: {
        const _rev = card.services?.apps?.identityRevision ?? 0;
        const apps = card.services?.apps;
        if (apps && typeof apps.formatTitle === "function" && card.appId !== "") {
            const formatted = String(apps.formatTitle(card.appId, card.title) ?? "");
            if (formatted !== "")
                return formatted;
        }
        void _rev;
        const mappedName = String(card.toplevel?.displayName ?? "");
        if (mappedName !== "" && (card.title === "" || card.title.toLowerCase() === card.appId.toLowerCase()))
            return mappedName;
        return card.title || mappedName || card.appId || card.services.i18n.tr("Window");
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

    MouseArea {
        z: 0
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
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
                onClicked: card.closeWindowRequested()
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

                readonly property bool hasPreview: Boolean((livePreview.item as ScreencopyView)?.hasContent)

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

                readonly property real fitScale: Math.min(
                    Math.max(1, previewViewport.width) / Math.max(1, card.winWidth),
                    Math.max(1, previewViewport.height) / Math.max(1, card.winHeight)
                )
                readonly property int fittedWidth: Math.max(1, Math.round(card.winWidth * previewViewport.fitScale))
                readonly property int fittedHeight: Math.max(1, Math.round(card.winHeight * previewViewport.fitScale))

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
