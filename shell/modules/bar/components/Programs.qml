// SPDX-License-Identifier: GPL-3.0-or-later
// The programs that run on this screen; off as Caelestia comes (Settings > Panels > Taskbar).
// New: looked at Tray.qml beside this and Tasks.qml of the style windows
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.bar.popouts
import qs.modules.nexus
import qs.pieces
import qs.utils

StyledRect {
    id: root

    required property string screenName
    required property PopoutState popouts
    readonly property var taskbar: SettingsKit.services?.taskbar ?? null
    readonly property var programs: root.taskbar?.programsOn(root.screenName) ?? []
    readonly property alias layout: layout

    signal asked(y: real)

    visible: root.programs.length > 0
    implicitWidth: Tokens.sizes.bar.innerWidth
    implicitHeight: visible ? layout.implicitHeight + Tokens.padding.medium * 2 : 0
    color: Colours.tPalette.surfaceContainer
    radius: Tokens.rounding.full

    ButtonPlaces {
        wm: SettingsKit.services?.wm ?? null
        screenName: root.screenName
        movedBy: [root.programs, root.width, root.height]
        buttons: () => root.programs.slice(0, 8).map((p, i) => ({ item: signs.itemAt(i), windows: p.windows }))
    }

    Column {
        id: layout

        anchors.centerIn: parent
        spacing: Tokens.spacing.small

        Repeater {
            id: signs

            model: ScriptModel {
                values: root.programs.slice(0, 8).map(p => p.key)
            }

            Item {
                id: sign

                required property string modelData
                readonly property var program: root.programs.find(p => p.key === sign.modelData) ?? null

                implicitWidth: Tokens.sizes.bar.innerWidth
                implicitHeight: icon.implicitSize + Tokens.padding.extraSmall

                IconImage {
                    id: icon

                    anchors.centerIn: parent
                    asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
                    implicitSize: Math.round(Tokens.sizes.bar.innerWidth * 0.55)
                    source: Icons.getAppIcon(sign.program?.appId ?? "", "image-missing")
                    opacity: sign.program?.windows.every(w => w.isMinimized) ? 0.4 : 1
                }

                StyledRect {
                    anchors.left: parent.left
                    anchors.leftMargin: 1
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: 3
                    implicitHeight: sign.program?.active ? icon.implicitSize * 0.7 : 4
                    radius: 2
                    color: sign.program?.active ? Colours.palette.primary : Colours.palette.outline

                    Behavior on implicitHeight {
                        Anim {}
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.taskbar.openProgram(sign.program)
                }

                DragHold {
                    id: hold

                    anchors.fill: parent
                    anchors.rightMargin: -Tokens.padding.medium
                    onContainsDragChanged: {
                        root.popouts.carry(hold, hold.containsDrag);
                        if (hold.containsDrag && root.popouts.byDrag && root.popouts.currentName !== `program-${sign.modelData}`)
                            root.popouts.hasCurrent = false;
                    }
                    onHeld: {
                        const all = sign.program?.windows ?? [];
                        if (all.length < 2)
                            root.taskbar.bringWindow(all[0]);
                        else
                            root.asked(hold.mapToItem(null, 0, hold.height / 2).y);
                    }
                }
            }
        }
    }
}
