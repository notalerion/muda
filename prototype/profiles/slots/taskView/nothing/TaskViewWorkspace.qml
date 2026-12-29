// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph workspace tile in Task View dock: Doto number, single red active dot,
// schematic/live mini layout preview, and + NEW workspace card.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"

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
        radius: 18
        color: wsCard.droppable
            ? wsCard.theme.s2
            : (wsMouse.containsMouse ? wsCard.theme.s2 : wsCard.theme.bg)
        border {
            width: (wsCard.isActiveWorkspace || wsCard.droppable) ? 2 : 1
            color: wsCard.droppable
                ? wsCard.theme.accent
                : (wsCard.isActiveWorkspace ? wsCard.theme.fg : (wsMouse.containsMouse ? wsCard.theme.mute : wsCard.theme.s3))
        }

        ColumnLayout {
            anchors {
                fill: parent
                margins: 10
            }
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                // Single Nothing red live dot on the active workspace
                Rectangle {
                    visible: wsCard.isActiveWorkspace && !wsCard.newWorkspace
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 6
                    implicitHeight: 6
                    radius: 3
                    color: wsCard.theme.accent
                }

                GlyphLabel {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    elide: Text.ElideRight
                    text: wsCard.newWorkspace
                        ? wsCard.tr("new workspace")
                        : (wsCard.name || `${wsCard.tr("ws")} ${String(wsCard.number).padStart(2, "0")}`) + (wsCard.screenLabel ? ` · ${wsCard.screenLabel}` : "")
                    px: 10
                    color: wsCard.isActiveWorkspace ? wsCard.theme.fg : wsCard.theme.grey
                }

                GlyphLabel {
                    visible: !wsCard.newWorkspace && !(wsMouse.containsMouse && wsCard.canClose)
                    Layout.alignment: Qt.AlignVCenter
                    text: String(wsCard.workspaceToplevels.length)
                    px: 10
                    color: wsCard.theme.mute
                }
            }

            Rectangle {
                id: miniStage

                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 10
                color: wsCard.theme.s1
                border {
                    width: 1
                    color: wsCard.theme.s3
                }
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
                                        live: wsCard.panelVisible && wsCard.visible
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
                color: wsCard.theme.fg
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
