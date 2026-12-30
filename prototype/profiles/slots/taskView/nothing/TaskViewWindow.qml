// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph window card in Task View: monochrome card, live ScreencopyView,
// drag feedback, and right-click Nothing context menu.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Wayland
import "../../../styles/nothing"

Item {
    id: winCard

    required property var services
    required property GlyphTheme theme
    required property var toplevel
    required property size previewSize
    property bool panelVisible: true
    property bool droppable: false

    signal activateRequested()

    readonly property int headerHeight: 38
    readonly property string address: String(winCard.toplevel?.address ?? "")
    readonly property string title: String(winCard.toplevel?.title ?? "")
    readonly property string appId: String(winCard.toplevel?.appId ?? "")
    readonly property bool isMinimized: Boolean(winCard.toplevel?.isMinimized)
    readonly property bool isFloating: Boolean(winCard.toplevel?.floating)
    readonly property bool isPinned: Boolean(winCard.toplevel?.pinned)
    readonly property var waylandToplevel: winCard.toplevel?.wayland ?? null

    function tr(text: string): string {
        return winCard.services?.i18n ? winCard.services.i18n.tr(text) : text;
    }

    function closeWindow(): void {
        if (winCard.address !== "" && winCard.services?.wm?.closeWindow)
            winCard.services.wm.closeWindow(winCard.address);
    }

    implicitWidth: Math.max(Math.round(winCard.previewSize.width) + 2, 150)
    implicitHeight: Math.round(winCard.previewSize.height) + winCard.headerHeight + 2
    width: implicitWidth
    height: implicitHeight

    scale: (cardMouse.pressedButtons & Qt.LeftButton || winCard.Drag.active) ? (winCard.droppable ? 0.42 : 0.96) : 1.0

    Behavior on scale {
        NumberAnimation {
            duration: 180
            easing.type: Easing.OutExpo
        }
    }

    Rectangle {
        id: frame

        anchors.fill: parent
        radius: 20
        color: winCard.Drag.active
            ? "transparent"
            : (cardMouse.containsMouse ? winCard.theme.s2 : winCard.theme.s1)
        border {
            width: cardMouse.containsMouse && !winCard.Drag.active ? 2 : 1
            color: winCard.Drag.active
                ? "transparent"
                : (cardMouse.containsMouse ? winCard.theme.fg : winCard.theme.s3)
        }
        clip: true

        MouseArea {
            id: cardMouse

            z: 0
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: event => {
                if (event.button === Qt.LeftButton) {
                    winCard.activateRequested();
                } else if (event.button === Qt.MiddleButton) {
                    winCard.closeWindow();
                    event.accepted = true;
                } else if (event.button === Qt.RightButton) {
                    contextMenuLoader.active = true;
                    (contextMenuLoader.item as Menu)?.popup(event.x, event.y);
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
                Layout.preferredHeight: winCard.headerHeight - 2
                Layout.leftMargin: 10
                Layout.rightMargin: 8
                opacity: winCard.Drag.active ? 0 : 1
                spacing: 8

                GlyphAppIcon {
                    Layout.alignment: Qt.AlignVCenter
                    services: winCard.services
                    iconName: winCard.appId
                    plateColor: winCard.theme.bg
                    borderColor: winCard.theme.s3
                    badgeSize: 22
                }

                Text {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    text: winCard.title || winCard.appId
                    color: winCard.isMinimized ? winCard.theme.grey : winCard.theme.fg
                    font {
                        family: winCard.theme.fonts.ui
                        pixelSize: 13
                    }
                }

                Rectangle {
                    visible: winCard.isMinimized
                    Layout.alignment: Qt.AlignVCenter
                    radius: 8
                    color: winCard.theme.bg
                    border {
                        width: 1
                        color: winCard.theme.s3
                    }
                    implicitWidth: minLbl.implicitWidth + 10
                    implicitHeight: 18

                    GlyphLabel {
                        id: minLbl

                        anchors.centerIn: parent
                        text: winCard.tr("min")
                        px: 9
                        color: winCard.theme.grey
                    }
                }

                Rectangle {
                    id: closePill

                    visible: cardMouse.containsMouse || closePillMa.containsMouse
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 22
                    implicitHeight: 22
                    radius: 11
                    color: closePillMa.containsMouse ? winCard.theme.fg : winCard.theme.bg
                    border {
                        width: 1
                        color: closePillMa.containsMouse ? winCard.theme.fg : winCard.theme.s3
                    }

                    Text {
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: "×"
                        color: closePillMa.containsMouse ? winCard.theme.ink : winCard.theme.fg
                        font {
                            family: winCard.theme.fonts.mono
                            pixelSize: 13
                        }
                    }

                    MouseArea {
                        id: closePillMa

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: event => {
                            event.accepted = true;
                            winCard.closeWindow();
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                opacity: winCard.Drag.active ? 0 : 1
                color: winCard.theme.s3
            }

            Item {
                id: previewArea

                Layout.fillWidth: true
                Layout.fillHeight: true
                opacity: winCard.isMinimized ? 0.72 : 1.0
                clip: true

                Rectangle {
                    anchors.fill: parent
                    color: winCard.theme.bg
                }

                Loader {
                    id: livePreview

                    anchors.fill: parent
                    active: winCard.panelVisible && winCard.visible && winCard.waylandToplevel !== null

                    sourceComponent: ScreencopyView {
                        captureSource: winCard.waylandToplevel
                        live: winCard.panelVisible && winCard.visible
                        constraintSize: Qt.size(Math.max(1, Math.round(previewArea.width)), Math.max(1, Math.round(previewArea.height)))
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
                            services: winCard.services
                            iconName: winCard.appId
                            plateColor: winCard.theme.s1
                            borderColor: winCard.theme.s3
                            badgeSize: 40
                        }

                        GlyphLabel {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(implicitWidth, Math.max(60, previewArea.width - 20))
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            text: winCard.title || winCard.appId
                            px: 10
                            color: winCard.theme.grey
                        }
                    }
                }
            }
        }
    }

    Loader {
        id: contextMenuLoader

        active: false

        sourceComponent: Menu {
            padding: 6
            background: Rectangle {
                implicitWidth: 210
                radius: 16
                color: winCard.theme.s1
                border {
                    width: 1
                    color: winCard.theme.s3
                }
            }

            MenuItem {
                id: pinItem

                text: winCard.isPinned ? winCard.tr("Unpin window") : winCard.tr("Pin on all workspaces")
                onTriggered: {
                    if (winCard.address !== "" && winCard.services?.wm?.pinWindow)
                        winCard.services.wm.pinWindow(winCard.address);
                }
                background: Rectangle {
                    radius: 10
                    color: pinItem.highlighted ? winCard.theme.s2 : "transparent"
                }
                contentItem: GlyphLabel {
                    text: pinItem.text
                    px: 10
                    color: pinItem.enabled ? winCard.theme.fg : winCard.theme.mute
                    verticalAlignment: Text.AlignVCenter
                    leftPadding: 8
                    rightPadding: 8
                }
            }

            MenuItem {
                id: programItem

                text: winCard.services?.wm?.isProgramPinned?.(winCard.appId) ? winCard.tr("Unpin program") : winCard.tr("Pin program on all workspaces")
                onTriggered: winCard.services.wm.pinProgram(winCard.address)
                background: Rectangle {
                    radius: 10
                    color: programItem.highlighted ? winCard.theme.s2 : "transparent"
                }
                contentItem: GlyphLabel {
                    text: programItem.text
                    px: 10
                    color: winCard.theme.fg
                    verticalAlignment: Text.AlignVCenter
                    leftPadding: 8
                    rightPadding: 8
                }
            }

            MenuItem {
                id: minItem

                text: winCard.isMinimized ? winCard.tr("Restore") : winCard.tr("Minimize")
                onTriggered: {
                    if (winCard.address === "")
                        return;
                    if (winCard.isMinimized && winCard.services?.wm?.restoreWindow)
                        winCard.services.wm.restoreWindow(winCard.address);
                    else if (winCard.services?.wm?.minimizeWindow)
                        winCard.services.wm.minimizeWindow(winCard.address);
                }
                background: Rectangle {
                    radius: 10
                    color: minItem.highlighted ? winCard.theme.s2 : "transparent"
                }
                contentItem: GlyphLabel {
                    text: minItem.text
                    px: 10
                    color: winCard.theme.fg
                    verticalAlignment: Text.AlignVCenter
                    leftPadding: 8
                    rightPadding: 8
                }
            }

            MenuItem {
                id: closeItem

                text: winCard.tr("Close")
                onTriggered: winCard.closeWindow()
                background: Rectangle {
                    radius: 10
                    color: closeItem.highlighted ? winCard.theme.s2 : "transparent"
                }
                contentItem: GlyphLabel {
                    text: closeItem.text
                    px: 10
                    color: winCard.theme.danger
                    verticalAlignment: Text.AlignVCenter
                    leftPadding: 8
                    rightPadding: 8
                }
            }
        }
    }
}
