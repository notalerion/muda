// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/clip/Clip.qml (`Entry`): the desktop in use is white;
// schematic/live mini layout preview, and + NEW workspace card.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

Item {
    id: wsCard

    required property var services
    required property GlyphTheme theme
    required property int workspace
    property int number: 0
    property string name: ""
    property string screenLabel: "" // when desktops of several screens are shown
    property bool canClose: false
    property bool editing: false
    property bool panelVisible: true
    property bool isActiveWorkspace: false
    property bool newWorkspace: false
    property bool droppable: false
    property real screenWidth: 1920
    property real screenHeight: 1080
    property var workspaceToplevels: []
    property real cardWidth: 200
    property real cardHeight: 136

    signal clicked()
    signal closeRequested()
    signal renamed(name: string)

    function edit(): void {
        nameEdit.text = wsCard.name;
        wsCard.editing = true;
        nameEdit.selectAll();
        nameEdit.forceActiveFocus();
    }

    readonly property bool lit: wsCard.isActiveWorkspace && !wsCard.newWorkspace && !wsCard.droppable
    readonly property real safeScreenHeight: Math.max(1, wsCard.screenHeight)

    function tr(text: string): string {
        return wsCard.services?.i18n ? wsCard.services.i18n.tr(text) : text;
    }

    width: wsCard.cardWidth
    height: wsCard.cardHeight
    implicitWidth: wsCard.cardWidth
    implicitHeight: wsCard.cardHeight

    scale: wsMouse.pressed ? 0.96 : 1.0

    Behavior on scale {
        NumberAnimation {
            duration: 160
            easing.type: Easing.OutCubic
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.corner(28)
        color: wsCard.lit ? Theme.fg : wsCard.droppable || wsMouse.containsMouse ? Theme.s3 : Theme.tile("panels")
        border { width: wsCard.droppable ? 2 : 0; color: Theme.accent }

        ColumnLayout {
            anchors {
                fill: parent
                margins: 10
            }
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                GlyphLabel {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    elide: Text.ElideRight
                    text: wsCard.newWorkspace
                        ? wsCard.tr("new workspace")
                        : (wsCard.name || `${wsCard.tr("ws")} ${String(wsCard.number).padStart(2, "0")}`) + (wsCard.screenLabel ? ` · ${wsCard.screenLabel}` : "")
                    px: 10
                    Layout.leftMargin: 6
                    color: wsCard.lit ? Theme.ink : Theme.fg
                }

                GlyphLabel {
                    visible: !wsCard.newWorkspace && !(wsMouse.containsMouse && wsCard.canClose)
                    Layout.alignment: Qt.AlignVCenter
                    Layout.rightMargin: 6
                    text: String(wsCard.workspaceToplevels.length)
                    px: 10
                    color: wsCard.lit ? Theme.ink : Theme.grey
                }
            }

            Rectangle {
                id: miniStage

                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 18
                color: Theme.bg
                clip: true

                Loader {
                    anchors.fill: parent
                    active: !wsCard.newWorkspace

                    sourceComponent: Item {
                        Repeater {
                            model: ScriptModel {
                                objectProp: "address"
                                values: wsCard.workspaceToplevels
                            }

                            delegate: Item {
                                id: miniWin

                                required property var modelData

                                readonly property ShellScreen winScreen: {
                                    const monName = String(miniWin.modelData?.monitor ?? "");
                                    if (monName !== "") {
                                        const screens = Quickshell.screens;
                                        for (let i = 0; i < screens.length; i++) {
                                            if (screens[i].name === monName)
                                                return screens[i];
                                        }
                                    }
                                    return null;
                                }
                                readonly property real monX: miniWin.winScreen ? miniWin.winScreen.x : 0
                                readonly property real monY: miniWin.winScreen ? miniWin.winScreen.y : 0
                                readonly property real monW: Math.max(1, miniWin.winScreen ? miniWin.winScreen.width : wsCard.screenWidth)
                                readonly property real monH: Math.max(1, miniWin.winScreen ? miniWin.winScreen.height : wsCard.safeScreenHeight)
                                readonly property real monScale: Math.min(miniStage.width / miniWin.monW, miniStage.height / miniWin.monH)

                                x: Math.round(((Number(miniWin.modelData?.x) || 0) - miniWin.monX) * miniWin.monScale)
                                y: Math.round(((Number(miniWin.modelData?.y) || 0) - miniWin.monY) * miniWin.monScale)
                                width: Math.max(14, Math.round((Number(miniWin.modelData?.width) || 320) * miniWin.monScale))
                                height: Math.max(10, Math.round((Number(miniWin.modelData?.height) || 200) * miniWin.monScale))

                                Loader {
                                    id: miniCopy

                                    anchors.fill: parent
                                    active: wsCard.panelVisible && wsCard.visible && Boolean(miniWin.modelData?.wayland)

                                    sourceComponent: ScreencopyView {
                                        captureSource: miniWin.modelData.wayland
                                        live: Boolean(wsCard.services?.wm?.liveWindows) && wsCard.panelVisible && wsCard.visible
                                        constraintSize: Qt.size(Math.max(1, miniWin.width), Math.max(1, miniWin.height))
                                    }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    visible: !Boolean((miniCopy.item as ScreencopyView)?.hasContent)
                                    radius: 3
                                    color: wsCard.theme.s2
                                    border {
                                        width: 1
                                        color: wsCard.theme.mute
                                    }
                                }
                            }
                        }
                    }
                }

                GlyphNum {
                    anchors.centerIn: parent
                    visible: wsCard.newWorkspace
                    text: "+"
                    px: 30
                    color: wsMouse.containsMouse ? wsCard.theme.fg : wsCard.theme.grey
                }

                Rectangle {
                    z: 2
                    visible: wsCard.droppable && !wsCard.newWorkspace
                    anchors.fill: parent
                    color: wsCard.theme.fade(wsCard.theme.accent, 0.16)
                }
            }
        }

        MouseArea {
            id: wsMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            onClicked: event => {
                if (event.button === Qt.MiddleButton) {
                    if (wsCard.canClose && !wsCard.newWorkspace)
                        wsCard.closeRequested();
                } else if (event.y < 32 && !wsCard.newWorkspace) {
                    // On the name row: the cross closes, the name is written anew
                    if (wsCard.canClose && event.x > width - 34)
                        wsCard.closeRequested();
                    else
                        wsCard.edit();
                } else {
                    wsCard.clicked();
                }
            }

            GlyphLabel {
                anchors {
                    right: parent.right
                    rightMargin: 12
                    top: parent.top
                    topMargin: 9
                }
                visible: wsMouse.containsMouse && wsCard.canClose && !wsCard.newWorkspace
                text: "×"
                px: 14
                color: wsCard.lit ? Theme.ink : Theme.fg
            }
        }

        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 6
            }
            visible: wsCard.editing
            height: 24
            radius: 8
            color: wsCard.theme.s2

            TextInput {
                id: nameEdit

                anchors {
                    fill: parent
                    leftMargin: 8
                    rightMargin: 8
                }
                clip: true
                maximumLength: 50
                verticalAlignment: TextInput.AlignVCenter
                color: wsCard.theme.fg
                selectionColor: wsCard.theme.accent
                font.pixelSize: 11
                Keys.onEscapePressed: wsCard.editing = false
                onAccepted: {
                    wsCard.renamed(text);
                    wsCard.editing = false;
                }
                onActiveFocusChanged: {
                    if (!activeFocus && wsCard.editing) {
                        wsCard.renamed(text);
                        wsCard.editing = false;
                    }
                }
            }
        }
    }
}
