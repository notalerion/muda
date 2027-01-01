// SPDX-License-Identifier: GPL-3.0-or-later
// The windows of one program as small still pictures: a press goes there, the cross closes it
// New: looked at ActiveWindow.qml beside this and WindowPreview.qml of the style windows
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.nexus
import qs.pieces
import qs.services

Column {
    id: root

    required property PopoutState popouts
    required property var program

    readonly property var all: root.program?.windows ?? []
    readonly property int previewWidth: Math.round(Tokens.sizes.bar.windowPreviewSize * 0.6)

    spacing: Tokens.spacing.small

    onAllChanged: {
        if (root.all.length === 0)
            root.popouts.hasCurrent = false;
    }

    Timer {
        interval: 1500
        running: root.popouts.byDrag && !root.popouts.dragged
        onTriggered: {
            root.popouts.byDrag = false;
            root.popouts.hasCurrent = false;
        }
    }

    Repeater {
        model: ScriptModel {
            values: root.all.map(w => w.address)
        }

        StyledRect {
            id: card

            required property string modelData
            readonly property var toplevel: root.all.find(w => w.address === card.modelData) ?? null
            readonly property int padding: Tokens.padding.small

            implicitWidth: root.previewWidth + card.padding * 2
            implicitHeight: body.implicitHeight + card.padding * 2
            radius: Tokens.rounding.medium
            color: card.toplevel?.activated ? Colours.tPalette.surfaceContainerHigh : "transparent"

            StateLayer {
                radius: card.radius
                onClicked: {
                    SettingsKit.services.taskbar.openWindow(card.toplevel);
                    root.popouts.hasCurrent = false;
                }
            }

            DragHold {
                id: hold

                anchors.fill: parent
                anchors.leftMargin: -Tokens.padding.extraLarge
                onContainsDragChanged: root.popouts.carry(hold, hold.containsDrag)
                onHeld: {
                    SettingsKit.services.taskbar.bringWindow(card.toplevel);
                    root.popouts.byDrag = false;
                    root.popouts.hasCurrent = false;
                }
            }

            ColumnLayout {
                id: body

                x: card.padding
                y: card.padding
                width: root.previewWidth
                spacing: Tokens.spacing.extraSmall

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    StyledText {
                        Layout.fillWidth: true
                        text: card.toplevel?.title || card.toplevel?.appId || ""
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: card.toplevel?.isMinimized ? Colours.palette.onSurfaceVariant : Colours.palette.onSurface
                    }

                    Item {
                        implicitWidth: cross.implicitHeight + Tokens.padding.extraSmall
                        implicitHeight: implicitWidth

                        StateLayer {
                            radius: Tokens.rounding.full
                            onClicked: SettingsKit.services.wm.closeWindow(card.modelData)
                        }

                        MaterialIcon {
                            id: cross

                            anchors.centerIn: parent
                            text: "close"
                        }
                    }
                }

                ClippingWrapperRectangle {
                    Layout.alignment: Qt.AlignHCenter
                    visible: picture.hasContent
                    color: "transparent"
                    radius: Tokens.rounding.small

                    ScreencopyView {
                        id: picture

                        captureSource: card.toplevel?.pictured !== false ? card.toplevel?.wayland ?? null : null
                        live: visible && Hypr.liveWindows
                        constraintSize: Qt.size(root.previewWidth, root.previewWidth * 0.7)
                    }
                }
            }
        }
    }
}
