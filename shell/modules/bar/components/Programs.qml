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
import qs.components.controls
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
                readonly property bool starting: sign.program?.starting ?? false
                readonly property real far: sign.program ? root.taskbar.howFar(sign.program) : -1
                readonly property int unread: sign.program ? root.taskbar.unreadOf(sign.program) : 0
                readonly property bool muted: sign.program ? root.taskbar.soundOf(sign.program) === "muted" : false
                readonly property bool waits: root.taskbar?.waitsFor(sign.program) ?? false
                property real beat: 1

                SequentialAnimation on beat {
                    running: sign.starting && root.visible && Tokens.anim.durations.large > 0
                    loops: Animation.Infinite

                    Anim {
                        from: 1
                        to: 0.35
                        type: Anim.StandardLarge
                    }
                    Anim {
                        from: 0.35
                        to: 1
                        type: Anim.StandardLarge
                    }
                }

                implicitWidth: Tokens.sizes.bar.innerWidth
                implicitHeight: icon.implicitSize + Tokens.padding.extraSmall

                IconImage {
                    id: icon

                    anchors.centerIn: parent
                    asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
                    implicitSize: Math.round(Tokens.sizes.bar.innerWidth * 0.55)
                    source: Icons.getAppIcon(sign.program?.appId ?? "", "image-missing")
                    opacity: sign.starting ? sign.beat : sign.program?.windows.every(w => w.isMinimized) ? 0.4 : 1
                }

                Loader {
                    anchors.centerIn: parent
                    active: sign.far >= 0
                    sourceComponent: CircularProgress {
                        implicitSize: sign.implicitHeight + layout.spacing
                        strokeWidth: 2
                        spacing: 1
                        value: sign.far
                        fgColour: root.taskbar.hasFailed(sign.program) ? Colours.palette.error : Colours.palette.primary
                    }
                }

                StyledRect {
                    visible: sign.unread > 0
                    anchors.left: icon.horizontalCenter
                    anchors.leftMargin: 2
                    anchors.bottom: icon.bottom
                    anchors.bottomMargin: -2
                    implicitWidth: Math.max(implicitHeight, number.implicitWidth + Tokens.padding.extraSmall * 2)
                    implicitHeight: number.implicitHeight
                    radius: Tokens.rounding.full
                    color: Colours.palette.primary

                    StyledText {
                        id: number

                        anchors.centerIn: parent
                        text: sign.unread > 99 ? "99+" : String(sign.unread)
                        color: Colours.palette.onPrimary
                        font.pixelSize: 10
                    }
                }

                StyledRect {
                    visible: sign.muted
                    anchors.left: icon.horizontalCenter
                    anchors.leftMargin: 4
                    anchors.top: icon.top
                    anchors.topMargin: -4
                    implicitWidth: 15
                    implicitHeight: 15
                    radius: Tokens.rounding.full
                    color: Colours.palette.surfaceContainerHighest

                    MaterialIcon {
                        anchors.centerIn: parent
                        text: "volume_off"
                        color: Colours.palette.onSurface
                        fontStyle: Tokens.font.icon.size(8).build()
                    }
                }

                StyledRect {
                    anchors.left: parent.left
                    anchors.leftMargin: 1
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: 3
                    implicitHeight: sign.waits || sign.program?.active ? icon.implicitSize * 0.7 : 4
                    radius: 2
                    color: sign.waits ? Colours.palette.error : sign.program?.active ? Colours.palette.primary : Colours.palette.outline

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
