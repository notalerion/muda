// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/clip/Clip.qml (`Entry`): the chosen one is white; live picture,
// drag feedback, and right-click Nothing context menu.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.pieces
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

    readonly property OverviewWindow win: OverviewWindow {
        services: winCard.services
        window: winCard.toplevel
    }

    readonly property int headerHeight: 52
    readonly property string role: String(winCard.services?.apps?.identity?.(winCard.win.appId)?.role ?? "")

    function tr(text: string): string {
        return winCard.services?.i18n ? winCard.services.i18n.tr(text) : text;
    }

    implicitWidth: Math.max(Math.round(winCard.previewSize.width) + 2, 150)
    implicitHeight: Math.round(winCard.previewSize.height) + winCard.headerHeight + 2
    width: implicitWidth
    height: implicitHeight

    scale: (cardMouse.pressedButtons & Qt.LeftButton || winCard.Drag.active) ? (winCard.droppable ? 0.42 : 0.96) : 1.0

    Behavior on scale {
        NumberAnimation {
            duration: Motion.time(180)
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
                    winCard.win.close();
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
                        names: [winCard.win.appId]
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
                    text: winCard.win.title || winCard.win.appId
                    color: winCard.lit ? Theme.ink : winCard.win.minimized ? Theme.grey : Theme.fg
                    font {
                        family: Theme.ui
                        weight: Font.Medium
                        pixelSize: 15
                    }
                }

                Rectangle {
                    visible: winCard.win.minimized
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
                            winCard.win.close();
                        }
                    }
                }
            }

            Item {
                id: previewArea

                Layout.fillWidth: true
                Layout.fillHeight: true
                opacity: winCard.win.minimized ? 0.72 : 1.0
                clip: true

                Rectangle {
                    anchors.fill: parent
                    color: winCard.theme.bg
                }

                WindowPicture {
                    id: livePreview

                    anchors.fill: parent
                    window: winCard.toplevel
                    shown: winCard.panelVisible
                    live: Boolean(winCard.services?.wm?.liveWindows)
                }

                Item {
                    anchors.fill: parent
                    visible: !livePreview.hasContent

                    Column {
                        anchors.centerIn: parent
                        spacing: 8

                        AppSign {
                            anchors.horizontalCenter: parent.horizontalCenter
                            names: [winCard.win.appId]
                            role: winCard.role
                            active: winCard.panelVisible
                        }

                        GlyphLabel {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(implicitWidth, Math.max(60, previewArea.width - 20))
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            text: winCard.win.title || winCard.win.appId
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

                text: winCard.win.pinned ? winCard.tr("Unpin window") : winCard.tr("Pin on all workspaces")
                onTriggered: winCard.win.pin()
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

                text: winCard.win.programPinned ? winCard.tr("Unpin program") : winCard.tr("Pin program on all workspaces")
                onTriggered: winCard.win.pinProgram()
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

                text: winCard.win.minimized ? winCard.tr("Restore") : winCard.tr("Minimize")
                onTriggered: winCard.win.minimizeOrRestore()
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
                onTriggered: winCard.win.close()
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
