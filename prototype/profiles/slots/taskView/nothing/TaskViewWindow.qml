// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/clip/Clip.qml (`Entry`): the chosen one is white; live ScreencopyView,
// drag feedback, and right-click Nothing context menu.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Wayland
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

Item {
    id: winCard

    required property var services
    required property GlyphTheme theme
    required property var toplevel
    required property size previewSize
    property bool panelVisible: true
    property bool droppable: false
    property bool selected: false
    readonly property bool lit: winCard.selected && !winCard.Drag.active

    signal activateRequested()

    readonly property int headerHeight: 52
    readonly property string address: String(winCard.toplevel?.address ?? "")
    readonly property string title: String(winCard.toplevel?.title ?? "")
    readonly property string appId: String(winCard.toplevel?.appId ?? "")
    readonly property string role: String(winCard.services?.apps?.identity?.(winCard.appId)?.role ?? "")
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
        radius: Theme.corner(28)
        color: winCard.Drag.active ? "transparent" : winCard.lit ? Theme.fg : cardMouse.containsMouse ? Theme.s3 : Theme.tile("panels")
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
                margins: 8
                topMargin: 0
            }
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: winCard.headerHeight - 8
                Layout.leftMargin: 4
                Layout.rightMargin: 4
                opacity: winCard.Drag.active ? 0 : 1
                spacing: 8

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 34
                    implicitHeight: 34
                    radius: 17
                    color: winCard.lit ? (Theme.light ? Theme.s1 : Theme.ink) : Theme.s3

                    AppSign {
                        anchors.centerIn: parent
                        width: 21
                        height: 21
                        names: [winCard.appId]
                        role: winCard.role
                        active: winCard.panelVisible
                    }
                }

                Text {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    text: winCard.title || winCard.appId
                    color: winCard.lit ? Theme.ink : winCard.isMinimized ? Theme.grey : Theme.fg
                    font {
                        family: Theme.ui
                        weight: Font.Medium
                        pixelSize: 15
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
                    implicitWidth: 28
                    implicitHeight: 28
                    radius: 14
                    color: closePillMa.containsMouse ? Theme.red : winCard.lit ? "transparent" : Theme.s2

                    Icon {
                        anchors.centerIn: parent
                        text: "\u{F0156}"
                        font.pixelSize: 16
                        color: closePillMa.containsMouse ? Theme.on(Theme.red) : winCard.lit ? Theme.ink : Theme.fg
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
                        live: Boolean(winCard.services?.wm?.liveWindows) && winCard.panelVisible && winCard.visible
                        constraintSize: Qt.size(Math.max(1, Math.round(previewArea.width)), Math.max(1, Math.round(previewArea.height)))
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
                            names: [winCard.appId]
                            role: winCard.role
                            active: winCard.panelVisible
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
                radius: 26
                color: winCard.theme.s1
                border {
                    width: 1
                    color: winCard.theme.s2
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
                    radius: 20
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
                    radius: 20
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
                    radius: 20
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
                    radius: 20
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
