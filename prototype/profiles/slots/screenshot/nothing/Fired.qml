// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/shot/Shot.qml, its flash and card (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing/glyph"

PanelWindow {
    id: root

    required property var services
    required property string shot
    required property rect area
    required property string surfaceNamespace

    signal edit
    signal done

    function tr(text: string): string {
        return root.services?.i18n?.tr(text) ?? text;
    }

    anchors { left: true; right: true; top: true; bottom: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: Region { item: card }
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: root.surfaceNamespace

    Stage {
        id: stage

        screen: root.screen

        Rectangle {
            id: flash

            x: root.area.x / stage.s
            y: root.area.y / stage.s
            width: root.area.width / stage.s
            height: root.area.height / stage.s
            color: Theme.fade(Theme.fg, 0.12)
            border { width: 2; color: Theme.fg }
            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Theme.glow
                shadowBlur: 0.7
                blurMax: 20
                shadowHorizontalOffset: 0
                shadowVerticalOffset: 0
            }
        }

        Rectangle {
            id: card

            property real t: 0

            x: stage.width - 28 - width + 48 * (1 - card.t)
            y: stage.height - 28 - height
            opacity: card.t
            width: 360
            height: col.height + 32
            radius: Theme.corner(40)
            color: Theme.s1
            border { width: 1; color: Theme.s2 }

            Column {
                id: col

                x: 16
                y: 16
                width: parent.width - 32
                spacing: 16

                Item {
                    width: parent.width
                    height: 184
                    layer.enabled: true
                    layer.effect: MultiEffect { maskEnabled: true; maskSource: round; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }

                    Rectangle { anchors.fill: parent; color: Theme.s2 }
                    Image {
                        anchors.fill: parent
                        source: Theme.url(root.shot)
                        sourceSize: Qt.size(656, 368)
                        fillMode: Image.PreserveAspectCrop
                        cache: false
                    }
                }
                Item {
                    width: parent.width
                    height: dims.height

                    Num { id: dims; x: 8; text: `${root.area.width}×${root.area.height}`; font.pixelSize: 30 }
                    Lb {
                        anchors { right: parent.right; rightMargin: 8; bottom: parent.bottom }
                        text: `${root.tr("saved")} · ${Theme.hh(new Date())}:${Qt.formatTime(new Date(), "mm")}`
                        px: 11
                    }
                }
                Lb { x: 8; width: parent.width - 16; elide: Text.ElideRight; text: root.tr("copied · click to edit"); px: 10 }
            }
            Rectangle { id: round; width: 328; height: 184; radius: Theme.corner(24); visible: false; layer.enabled: true }

            MouseArea {
                id: pointer

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => mouse.button === Qt.LeftButton ? root.edit() : root.done()
            }
        }
    }

    SequentialAnimation {
        running: true
        paused: running && pointer.containsMouse && card.t === 1
        onFinished: root.done()

        ParallelAnimation {
            NumberAnimation { target: flash; property: "opacity"; from: 1; to: 0; duration: 900; easing.type: Easing.OutQuad }
            NumberAnimation { target: card; property: "t"; from: 0; to: 1; duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide }
        }
        PauseAnimation { duration: 2200 }
        NumberAnimation { target: card; property: "t"; to: 0; duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide }
    }
}
