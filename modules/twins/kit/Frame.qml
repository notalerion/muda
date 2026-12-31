// SPDX-License-Identifier: GPL-3.0-or-later
// The window of a program: colours, title row with the caption buttons, and what is inside.
// Closing goes through askClose, so a program can ask to save first.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

FloatingWindow {
    id: root

    property string name: ""
    property string iconName: ""
    property int titleHeight: 32
    property bool plainTitle: true          // icon and name; false when the program fills the row itself
    property bool titleShown: true
    property var captions: ["minimize", "maximize", "close"]
    property var askClose: () => Qt.quit()
    property alias titleItems: titleItems.data
    property color titleColor: "transparent"
    readonly property bool dark: look.dark
    readonly property real clear: look.clear // of the window's own colour, when the style blurs behind windows
    default property alias body: body.data
    readonly property alias overlay: overlay

    readonly property color accentColor: look.accentColor
    readonly property color accentInk: look.accentInk
    property color base: look.base
    readonly property color content: Qt.alpha(look.content, root.clear > 0 ? 0.35 : 1)
    readonly property color line: look.line
    readonly property color text: look.text
    readonly property color dim: look.dim
    readonly property color off: look.off
    readonly property color hover: look.hover
    readonly property color pressed: look.pressed
    readonly property color menu: look.menu
    readonly property color stroke: look.stroke
    readonly property color control: look.control
    readonly property string font: Glyphs.uiFont
    // Hyprland calls every window maximized; the size tells the truth
    readonly property bool filled: root.screen ? root.width >= root.screen.width - 24 : false

    function fill(): void {
        Quickshell.execDetached(["hyprctl", "eval", "hl.dispatch(hl.dsp.window.fullscreen({ mode = 'maximized' }))"]);
    }

    // All words pass here, so tools/words finds them
    function tr(text: string): string {
        return text;
    }

    title: root.name
    color: Qt.alpha(root.base, 1 - root.clear)
    surfaceFormat.opaque: false // it may turn see-through while open
    onClosed: Qt.quit()

    Look {
        id: look

        name: "windows"
    }

    Loader {
        source: "Fingers.qml"
    }

    Item {
        id: overlay

        anchors.fill: parent

        Item {
            id: body

            anchors.fill: parent
            anchors.topMargin: root.titleShown ? root.titleHeight : 0
        }

        Rectangle {
            visible: root.titleShown
            width: parent.width
            height: root.titleHeight
            color: root.titleColor

            MouseArea {
                anchors.fill: parent
                onDoubleClicked: if (root.captions.includes("maximize")) root.fill()

                DragHandler {
                    target: null
                    dragThreshold: 4
                    onActiveChanged: {
                        if (active)
                            root.startSystemMove();
                    }
                }
            }

            Image {
                visible: root.plainTitle
                x: 16
                y: Math.round((parent.height - 16) / 2)
                width: 16
                height: 16
                sourceSize: Qt.size(48, 48)
                mipmap: true
                source: Quickshell.iconPath(root.iconName, true)
            }

            Words {
                visible: root.plainTitle
                x: 48
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, parent.width - 52 - 46 * root.captions.length)
                ui: root
                text: root.name
            }

            Item {
                id: titleItems

                width: parent.width - 46 * root.captions.length
                height: parent.height
            }

            Row {
                anchors.right: parent.right

                Repeater {
                    model: root.captions

                    Rectangle {
                        id: caption

                        required property string modelData
                        readonly property bool closes: modelData === "close"

                        width: 46
                        height: Math.min(40, root.titleHeight)
                        color: captionMouse.containsMouse ? (closes ? (captionMouse.pressed ? "#b62d1f" : "#c42b1c") : captionMouse.pressed ? root.pressed : root.hover) : "transparent"

                        Icon {
                            anchors.centerIn: parent
                            size: 10
                            name: `caption-${caption.modelData === "maximize" && root.filled ? "restore" : caption.modelData}`
                            color: caption.closes && captionMouse.containsMouse ? "#ffffff" : root.text
                        }

                        MouseArea {
                            id: captionMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                if (caption.closes)
                                    root.askClose();
                                else if (caption.modelData === "maximize")
                                    root.fill();
                                else // Hyprland itself has no minimize; ours keeps the window in the taskbar
                                    Quickshell.execDetached(["hyprctl", "eval", "require('hyprland.minimize').minimize()"]);
                            }
                        }
                    }
                }
            }
        }
    }
}
