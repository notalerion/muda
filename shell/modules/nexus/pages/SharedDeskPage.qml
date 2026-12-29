// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common

// Standard Nexus settings page for Shared Desk (docs/tasks/57-shared-desk.md).
// Uses only core Nexus controls + SettingsKit tokens so it takes the active style
// (windows, nothing, default) automatically, with drag-to-arrange computer tiles.
// The program behind it is a module of the role "shared-desk"; one at a time is on.
PageBase {
    id: root

    title: Tr.tr("Shared desk")

    readonly property var desk: SharedDesk
    readonly property bool twin: desk.twin
    property string draggingFp: ""
    property string hoverEdge: ""

    readonly property list<MenuItem> programItems: [
        MenuItem {
            text: "TwinDesk"
        },
        MenuItem {
            text: "lan-mouse"
        }
    ]

    readonly property list<string> roleValues: ["both", "give", "receive", "auto"]
    readonly property list<MenuItem> roleItems: [
        MenuItem {
            text: Tr.tr("Send and receive")
        },
        MenuItem {
            text: Tr.tr("Send only")
        },
        MenuItem {
            text: Tr.tr("Receive only")
        },
        MenuItem {
            text: Tr.tr("Automatic (send on battery)")
        }
    ]

    readonly property color accentColor: SettingsKit.active
        ? SettingsKit.colorValue("accent", Colours.palette.primary)
        : Colours.palette.primary
    readonly property color fgColor: SettingsKit.active
        ? SettingsKit.colorValue("fg", Colours.palette.onSurface)
        : Colours.palette.onSurface
    readonly property color subfgColor: SettingsKit.active
        ? SettingsKit.colorValue("subfg", Colours.palette.onSurfaceVariant)
        : Colours.palette.onSurfaceVariant
    readonly property color tileBg: SettingsKit.active
        ? SettingsKit.colorValue("cardColor", Colours.palette.surfaceContainerHigh)
        : Colours.palette.surfaceContainerHigh
    readonly property color tileBorder: SettingsKit.active
        ? SettingsKit.colorValue("cardBorderColor", Colours.palette.outlineVariant)
        : Colours.palette.outlineVariant

    function edgeLabel(side: string): string {
        if (side === "left")
            return Tr.tr("Left");
        if (side === "right")
            return Tr.tr("Right");
        if (side === "top")
            return Tr.tr("Top");
        return Tr.tr("Bottom");
    }

    function roleLabel(r: string): string {
        const idx = roleValues.indexOf(r);
        return idx >= 0 ? roleItems[idx].text : roleItems[0].text;
    }

    function nearestEdge(dx: real, dy: real): string {
        if (Math.abs(dx) >= Math.abs(dy))
            return dx < 0 ? "left" : "right";
        return dy < 0 ? "top" : "bottom";
    }

    Component.onCompleted: root.desk.hold(true)
    Component.onDestruction: root.desk.hold(false)

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader {
            text: Tr.tr("Arrange computers")
            first: true
        }

        // Visual drag-to-arrange desk layout canvas
        ConnectedRect {
            useKitChrome: true
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: 240

            Item {
                id: deskCanvas

                anchors.fill: parent
                anchors.margins: 12

                readonly property real cx: width / 2
                readonly property real cy: height / 2
                readonly property int tileW: 112
                readonly property int tileH: 64

                function slotPos(side: string): var {
                    const pad = 14;
                    if (side === "left")
                        return { x: Math.max(8, cx - tileW * 1.5 - pad), y: cy - tileH / 2 };
                    if (side === "right")
                        return { x: Math.min(width - tileW - 8, cx + tileW * 0.5 + pad), y: cy - tileH / 2 };
                    if (side === "top")
                        return { x: cx - tileW / 2, y: Math.max(8, cy - tileH * 1.5 - pad) };
                    return { x: cx - tileW / 2, y: Math.min(height - tileH - 8, cy + tileH * 0.5 + pad) };
                }

                // Subtle edge drop zones shown while dragging a paired computer
                Repeater {
                    model: ["left", "right", "top", "bottom"]

                    delegate: Rectangle {
                        id: dropZone

                        required property string modelData
                        readonly property var pos: deskCanvas.slotPos(dropZone.modelData)

                        x: pos.x
                        y: pos.y
                        width: deskCanvas.tileW
                        height: deskCanvas.tileH
                        radius: 8
                        visible: root.draggingFp !== ""
                        color: root.hoverEdge === dropZone.modelData ? Qt.alpha(root.accentColor, 0.18) : "transparent"
                        border.width: root.hoverEdge === dropZone.modelData ? 2 : 1
                        border.color: root.hoverEdge === dropZone.modelData ? root.accentColor : root.tileBorder

                        Text {
                            anchors.centerIn: parent
                            text: root.edgeLabel(dropZone.modelData)
                            color: root.subfgColor
                            font.pixelSize: 11
                        }
                    }
                }

                // Center tile: This computer
                Rectangle {
                    id: localTile

                    x: Math.round(deskCanvas.cx - width / 2)
                    y: Math.round(deskCanvas.cy - height / 2)
                    width: deskCanvas.tileW
                    height: deskCanvas.tileH
                    radius: 8
                    color: Qt.alpha(root.accentColor, 0.16)
                    border.width: 2
                    border.color: root.accentColor

                    Column {
                        anchors.centerIn: parent
                        width: parent.width - 10
                        spacing: 2

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: Tr.tr("This computer")
                            color: root.fgColor
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: root.twin ? (root.desk.deskEnabled ? Tr.tr("On") : Tr.tr("Off")) : root.roleLabel(root.desk.role)
                            color: root.subfgColor
                            font.pixelSize: 10
                        }
                    }
                }

                // Draggable paired peer tiles
                Repeater {
                    model: root.desk.peers

                    delegate: Rectangle {
                        id: peerTile

                        required property var modelData
                        readonly property string fp: String(peerTile.modelData?.fingerprint ?? "")
                        readonly property string side: String(peerTile.modelData?.position ?? "right")
                        readonly property string labelText: String(peerTile.modelData?.label || peerTile.fp.slice(0, 11))
                        readonly property var restPos: deskCanvas.slotPos(peerTile.side)

                        x: restPos.x
                        y: restPos.y
                        width: deskCanvas.tileW
                        height: deskCanvas.tileH
                        radius: 8
                        z: dragArea.drag.active ? 10 : 2
                        color: root.tileBg
                        border.width: dragArea.drag.active ? 2 : 1
                        border.color: dragArea.drag.active ? root.accentColor : root.tileBorder

                        Column {
                            anchors.centerIn: parent
                            width: parent.width - 12
                            spacing: 2

                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: peerTile.labelText
                                color: root.fgColor
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: !root.twin ? root.edgeLabel(peerTile.side) : peerTile.modelData.connected ? Tr.tr("Connected") : Tr.tr("Not connected")
                                color: root.subfgColor
                                font.pixelSize: 10
                            }
                        }

                        MouseArea {
                            id: dragArea

                            anchors.fill: parent
                            enabled: !root.twin || root.desk.deskEnabled
                            cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            drag.target: peerTile
                            drag.minimumX: 4
                            drag.maximumX: deskCanvas.width - peerTile.width - 4
                            drag.minimumY: 4
                            drag.maximumY: deskCanvas.height - peerTile.height - 4

                            onPressed: {
                                root.draggingFp = peerTile.fp;
                                root.hoverEdge = peerTile.side;
                            }

                            onPositionChanged: {
                                if (!drag.active)
                                    return;
                                const dx = (peerTile.x + peerTile.width / 2) - deskCanvas.cx;
                                const dy = (peerTile.y + peerTile.height / 2) - deskCanvas.cy;
                                root.hoverEdge = root.nearestEdge(dx, dy);
                            }

                            onReleased: {
                                const targetSide = root.hoverEdge || peerTile.side;
                                root.draggingFp = "";
                                root.hoverEdge = "";
                                if (targetSide !== peerTile.side)
                                    root.desk.movePeer(peerTile.fp, targetSide);
                                else {
                                    peerTile.x = peerTile.restPos.x;
                                    peerTile.y = peerTile.restPos.y;
                                }
                            }
                        }
                    }
                }

                Text {
                    visible: root.desk.peers.length === 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    text: root.twin ? Tr.tr("Pair a computer or a phone, then drag it to its place") : Tr.tr("Add a paired computer to drag and arrange its edge")
                    color: root.subfgColor
                    font.pixelSize: 11
                }
            }
        }

        RowButton {
            visible: root.twin && (!root.desk.built || root.desk.building)
            first: true
            last: true
            Layout.topMargin: Tokens.spacing.small
            icon: "build"
            text: root.desk.building ? Tr.tr("Building TwinDesk. Click to cancel") : Tr.tr("Build TwinDesk")
            subtext: root.desk.building ? root.desk.buildStep : Tr.tr("It is not built yet: downloads about 118 MB from github.com and npmjs.org, compiles it and turns the shared desk on")
            onClicked: root.desk.building ? root.desk.stopBuild() : root.desk.build()
        }

        // What TwinDesk does not let others do from outside happens in its own window
        RowButton {
            visible: root.twin
            first: true
            last: true
            Layout.topMargin: Tokens.spacing.small
            icon: "add_link"
            text: Tr.tr("Pair a computer or a phone")
            subtext: root.desk.deskEnabled ? Tr.tr("Opens TwinDesk; both sides show the same number") : Tr.tr("Turn the shared desk on first")
            trailingIcon: "open_in_new"
            disabled: !root.desk.deskEnabled
            onClicked: root.desk.openWindow()
        }

        SectionHeader {
            text: Tr.tr("Sharing switches")
        }

        SelectRow {
            first: true
            visible: root.desk.installed.length > 1
            label: Tr.tr("Program")
            subtext: Tr.tr("Every computer needs the same one")
            menuItems: root.programItems
            active: root.programItems[root.desk.programs.findIndex(p => p.module === root.desk.module)]
            onSelected: item => root.desk.setProgram(root.desk.programs[root.programItems.indexOf(item)].module)
        }

        ToggleRow {
            first: root.desk.installed.length < 2
            disabled: root.twin && !root.desk.built
            text: Tr.tr("Enable shared desk")
            subtext: root.desk.statusMessage || Tr.tr("Share with paired computers on this network")
            checked: root.desk.deskEnabled
            onToggled: root.desk.setDeskEnabled(checked)
        }

        ToggleRow {
            text: Tr.tr("Share pointer and keyboard")
            subtext: Tr.tr("Move the pointer over the edge of the screen to the next computer")
            checked: root.desk.pointerEnabled
            onToggled: root.desk.setSetting("pointer", checked)
        }

        ToggleRow {
            text: Tr.tr("Share clipboard")
            subtext: Tr.tr("Encrypted text and images; password-manager entries are skipped")
            checked: root.desk.clipboardEnabled
            onToggled: root.desk.setSetting("clipboard", checked)
        }

        ToggleRow {
            last: !root.twin
            text: root.twin ? Tr.tr("Share files") : Tr.tr("Share copied files")
            subtext: root.twin ? Tr.tr("Ctrl+Alt+C copies files, Ctrl+Alt+V pastes them on the other computer; they never replace or open anything") : Tr.tr("Off by default; every copied file is sent at once (max 20 files within the total limit), saved in one folder, never overwritten or opened")
            checked: root.desk.filesEnabled
            onToggled: root.desk.setSetting("files", checked)
        }

        ToggleRow {
            visible: root.twin
            last: true
            text: Tr.tr("Phone")
            subtext: Tr.tr("Lets a phone with the TwinDesk app join, also over Bluetooth")
            checked: root.desk.phoneEnabled
            onToggled: root.desk.setSetting("phone", checked)
        }

        SectionHeader {
            visible: !root.twin
            text: Tr.tr("Limits and pairing")
        }

        SelectRow {
            visible: !root.twin
            first: true
            label: Tr.tr("Direction")
            subtext: Tr.tr("Control whether this computer sends, receives, or both")
            menuItems: root.roleItems
            active: root.roleItems[Math.max(0, root.roleValues.indexOf(root.desk.role))]
            onSelected: item => {
                const idx = root.roleItems.indexOf(item);
                if (idx >= 0)
                    root.desk.setSetting("role", root.roleValues[idx]);
            }
        }

        StepperRow {
            visible: !root.twin
            label: Tr.tr("Clipboard size limit (MB)")
            subtext: Tr.tr("Copies larger than this limit are never sent")
            value: root.desk.clipboardMaxMb
            from: 1
            to: 50
            stepSize: 1
            onMoved: v => root.desk.setSetting("clipboard_max_mb", Math.round(v))
        }

        StepperRow {
            visible: !root.twin
            label: Tr.tr("File size limit (MB)")
            subtext: Tr.tr("Maximum total size per copied batch; larger files are refused")
            value: root.desk.fileMaxMb
            from: 1
            to: 100
            stepSize: 5
            onMoved: v => root.desk.setSetting("file_max_mb", Math.round(v))
        }

        InfoRow {
            visible: !root.twin
            label: Tr.tr("Received files folder")
            value: root.desk.fileReceiveDir !== "" ? root.desk.fileReceiveDir : Tr.tr("~/Downloads/SharedDesk")
        }

        InfoRow {
            visible: !root.twin
            last: true
            label: Tr.tr("Certificate fingerprint")
            value: root.desk.localFingerprint !== "" ? root.desk.localFingerprint.slice(0, 23) + "..." : Tr.tr("Not generated yet")
        }
    }
}
