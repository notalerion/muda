// SPDX-License-Identifier: GPL-3.0-or-later
// The window of a program: colours, title row with the caption buttons, and what is inside.
// Closing goes through askClose, so a program can ask to save first.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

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
    property bool dark: true
    property string accent: ""
    property string ramp: ""
    property real clear: 0                  // of the window's own colour, when the style blurs behind windows
    default property alias body: body.data
    readonly property alias overlay: overlay

    // Windows shows a lighter shade of the accent on dark and a darker one on light
    readonly property color accentColor: {
        if (root.accent === "" || Qt.colorEqual(root.accent, "#0078d4") || Qt.colorEqual(root.accent, "#4cc2ff"))
            return root.dark ? "#4cc2ff" : "#0067c0";
        const c = Qt.color(root.accent);
        return Qt.hsla(c.hslHue, c.hslSaturation, root.dark ? Math.max(c.hslLightness, 0.65) : Math.min(c.hslLightness, 0.38), 1);
    }
    readonly property color accentInk: root.dark ? "#000000" : "#ffffff"
    property color base: root.dark ? "#202020" : "#f3f3f3"
    readonly property color content: Qt.alpha(root.dark ? "#272727" : "#f9f9f9", root.clear > 0 ? 0.35 : 1)
    readonly property color line: root.dark ? "#1d1d1d" : "#e5e5e5"
    readonly property color text: root.dark ? "#ffffff" : "#1a1a1a"
    readonly property color dim: root.dark ? "#c5c5c5" : "#5f5f5f"
    readonly property color off: root.dark ? "#787878" : "#a0a0a0"
    readonly property color hover: root.dark ? "#0fffffff" : "#0a000000"
    readonly property color pressed: root.dark ? "#0affffff" : "#06000000"
    readonly property color menu: root.dark ? "#2c2c2c" : "#f9f9f9"
    readonly property color stroke: root.dark ? "#454545" : "#d0d0d0"
    readonly property color control: root.dark ? "#2d2d2d" : "#fdfdfd"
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

    // hypr/hyprland/profiles.lua keeps the style in use here
    FileView {
        id: stateFile

        function read(): void {
            let look = {};
            try {
                look = JSON.parse(stateFile.text()).look ?? {};
            } catch (e) {}
            root.dark = look.mode !== "light";
            root.accent = look.accent || "";
            root.ramp = look.ramp || "";
            root.clear = look.blur === true ? Math.max(0, Math.min(90, Number(look.clear) || 0)) / 100 : 0;
        }

        path: Quickshell.env("MUDA_HYPR_PROFILE_STATE") || `${Quickshell.env("XDG_RUNTIME_DIR")}/hypr/${Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")}/muda-profile.json`
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: read()
        onLoadFailed: read()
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
