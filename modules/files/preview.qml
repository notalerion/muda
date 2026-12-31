//@ pragma AppId muda-preview
//@ pragma ShellId muda-preview
// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at KDEGlance (needs compiling) and modules/twins/kit/Frame (takes the keyboard)
// The window of ./preview: runs in its sandbox and reads /told/now.json. It never takes the keyboard, that stays in Files.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "viewer"
import "kit" as Kit

ShellRoot {
    id: root

    settings.watchFiles: false

    property var shown: ({ style: "default", look: {}, type: "gone" })
    property var skin: ({ corner: 8, titleHeight: 40, signs: "fluent", titleSize: 12, border: 1 })
    property int step: 0
    readonly property var ways: {
        if (root.shown.type !== "file")
            return ["Info"];
        const kind = (root.shown.mime ?? "").split("/")[0];
        const first = root.shown.mime === "application/pdf" ? "Pages" : { image: "Picture", video: "Film", audio: "Film" }[kind];
        return first ? [first, "Words", "Info"] : ["Words", "Info"];
    }
    readonly property string way: root.shown.size === 0 ? "Info" : root.ways[Math.min(root.step, root.ways.length - 1)]
    readonly property url source: `file://${(root.shown.file ?? "").split("/").map(encodeURIComponent).join("/")}`

    function tr(text: string): string {
        return text;
    }

    function next(): void {
        root.step++;
        root.draw();
    }

    function draw(): void {
        const view = `viewer/${root.way}.qml`;
        const given = { shown: root.shown, source: root.source };
        if (root.way === "Picture" && content.source.toString().endsWith(view))
            Object.assign(content.item, given);
        else
            content.setSource(view, Object.assign({ look: look, skin: root.skin, room: window.room }, given));
    }

    FileView {
        path: "/told/now.json"
        printErrors: false
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            root.step = 0;
            root.shown = JSON.parse(text());
            root.draw();
        }
    }

    FileView {
        path: Qt.resolvedUrl(`viewer/skins/${root.shown.style}.json`).toString().replace("file://", "")
        blockLoading: true
        onLoaded: root.skin = JSON.parse(text())
    }

    QtObject {
        id: frame

        readonly property bool dark: root.shown.look.mode !== "light"
        readonly property string ramp: root.shown.look.ramp ?? ""
        readonly property color accentColor: {
            const own = root.shown.look.accent;
            if (!own)
                return frame.dark ? "#4cc2ff" : "#0067c0";
            const c = Qt.color(own);
            return Qt.hsla(c.hslHue, c.hslSaturation, frame.dark ? Math.max(c.hslLightness, 0.65) : Math.min(c.hslLightness, 0.38), 1);
        }
        readonly property color accentInk: frame.dark ? "#000000" : "#ffffff"
        readonly property string font: Kit.Glyphs.uiFont
    }

    PanelWindow {
        id: window

        readonly property real most: 0.8
        readonly property size room: Qt.size((screen?.width ?? 1280) * most, (screen?.height ?? 720) * most - root.skin.titleHeight)
        readonly property size natural: content.item?.natural ?? Qt.size(0, 0)
        readonly property size inner: {
            if (root.way === "Info")
                return Qt.size(Math.min(460, room.width), Math.min(320, room.height));
            if (natural.width <= 0)
                return Qt.size(Math.min(820, room.width), Math.min(900, room.height));
            const scale = Math.min(1, room.width / natural.width, room.height / natural.height);
            return Qt.size(Math.max(Math.min(320, room.width), natural.width * scale), Math.max(120, natural.height * scale));
        }

        implicitWidth: Math.round(inner.width)
        implicitHeight: Math.round(inner.height + root.skin.titleHeight)
        visible: !["Picture", "Film"].includes(root.way) || natural.width > 0
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "muda-preview"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Look {
            id: look

            style: root.shown.style
            frame: frame
        }

        Rectangle {
            anchors.fill: parent
            radius: root.skin.corner
            color: look.base
            border.width: root.skin.border
            border.color: look.stroke

            Text {
                anchors.left: parent.left
                anchors.right: close.left
                anchors.leftMargin: 16
                anchors.rightMargin: 8
                height: root.skin.titleHeight
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                text: root.shown.name ?? ""
                color: look.text
                font.family: look.font
                font.pixelSize: root.skin.titleSize
            }

            Press {
                id: close

                anchors.right: parent.right
                anchors.rightMargin: 6
                y: Math.round((root.skin.titleHeight - height) / 2)
                look: look
                skin: root.skin
                name: "caption-close"
                signSize: 10
                onPressed: Qt.quit()
            }

            Loader {
                id: content

                anchors.fill: parent
                anchors.topMargin: root.skin.titleHeight
                anchors.leftMargin: root.skin.border
                anchors.rightMargin: root.skin.border
                anchors.bottomMargin: root.way === "Picture" ? root.skin.border : Math.max(root.skin.border, root.skin.corner / 2)

                Connections {
                    target: content.item

                    function onFailed(): void {
                        Qt.callLater(root.next);
                    }
                }
            }
        }
    }
}
