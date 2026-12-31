// SPDX-License-Identifier: GPL-3.0-or-later
// Colour picker: a still picture of every screen, a magnifier at the pointer; a click copies the colour.
// Escape or the right button leaves it.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

Variants {
    id: root

    // Colours, font and roundness of the style: { bg, fg, muted, border, font, radius }
    required property var look

    signal picked(colour: string)
    signal cancelled

    model: Screens.screens

    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: win

        required property ShellScreen modelData

        readonly property int cell: 9
        readonly property int cells: 13
        // The picked pixel of the picture, and its colour
        readonly property int px: Math.max(0, Math.min(picture.sourceSize.width - 1, Math.floor(area.mouseX * picture.sourceSize.width / win.width)))
        readonly property int py: Math.max(0, Math.min(picture.sourceSize.height - 1, Math.floor(area.mouseY * picture.sourceSize.height / win.height)))
        property string colour: ""
        property var shot: null

        screen: win.modelData
        color: "transparent"
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        WlrLayershell.namespace: "muda-color-picker"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: Hypr.focusedMonitor?.name === win.modelData.name ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand

        ScreencopyView {
            id: still

            anchors.fill: parent
            captureSource: win.modelData
            live: false
            onHasContentChanged: {
                if (!hasContent || win.shot || picture.status === Image.Ready)
                    return;
                // As many pixels as the screen has, the right way round on a turned one
                let w = sourceSize.width;
                let h = sourceSize.height;
                if ((w > h) !== (width > height))
                    [w, h] = [h, w];
                grabToImage(result => {
                    win.shot = result;
                    picture.source = result.url;
                }, Qt.size(w, h));
            }
        }

        // Reads one pixel, enlarged so that the scale of the screen does not mix it with others
        Canvas {
            id: reader

            width: 8
            height: 8
            opacity: 0
            onPaint: {
                if (picture.status !== Image.Ready)
                    return;
                const ctx = getContext("2d");
                ctx.drawImage(picture, win.px, win.py, 1, 1, 0, 0, 8, 8);
                const d = ctx.getImageData(4, 4, 1, 1).data;
                win.colour = "#" + [d[0], d[1], d[2]].map(v => v.toString(16).padStart(2, "0")).join("").toUpperCase();
            }

            Connections {
                target: win

                function onPxChanged(): void {
                    reader.requestPaint();
                }
                function onPyChanged(): void {
                    reader.requestPaint();
                }
            }
        }

        MouseArea {
            id: area

            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.CrossCursor
            focus: true
            Keys.onEscapePressed: root.cancelled()
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton)
                    root.cancelled();
                else if (win.colour !== "")
                    root.picked(win.colour);
            }
        }

        Rectangle {
            id: card

            readonly property int gap: 20

            visible: picture.status === Image.Ready && area.containsMouse
            x: area.mouseX + gap + width > win.width ? area.mouseX - gap - width : area.mouseX + gap
            y: area.mouseY + gap + height > win.height ? area.mouseY - gap - height : area.mouseY + gap
            width: loupe.width + 16
            height: loupe.height + 48
            radius: root.look.radius
            color: root.look.bg
            border.width: 1
            border.color: root.look.border

            Item {
                id: loupe

                x: 8
                y: 8
                width: win.cell * win.cells
                height: width
                clip: true

                Image {
                    id: picture

                    x: (Math.floor(win.cells / 2) - win.px) * win.cell
                    y: (Math.floor(win.cells / 2) - win.py) * win.cell
                    width: sourceSize.width * win.cell
                    height: sourceSize.height * win.cell
                    smooth: false
                    onStatusChanged: {
                        if (status === Image.Ready && win.shot) {
                            win.shot.destroy();
                            win.shot = null;
                        }
                        reader.requestPaint();
                    }
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: win.cell + 4
                    height: width
                    color: "transparent"
                    border.width: 2
                    border.color: "#000000"

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 1
                        color: "transparent"
                        border.width: 1
                        border.color: "#ffffff"
                    }
                }
            }

            Rectangle {
                id: swatch

                x: 8
                anchors.verticalCenter: value.verticalCenter
                width: 20
                height: 20
                radius: Math.min(10, root.look.radius)
                color: win.colour || "transparent"
                border.width: 1
                border.color: root.look.border
            }

            Text {
                id: value

                anchors {
                    left: swatch.right
                    leftMargin: 8
                    top: loupe.bottom
                    bottom: parent.bottom
                }
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.PlainText
                text: win.colour
                color: root.look.fg
                font.family: root.look.font
                font.pixelSize: 14
            }
        }
    }
}
