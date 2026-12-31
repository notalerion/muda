// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/shot/Shot.qml, its aim (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing/glyph"

Stage {
    id: root

    required property var services
    property real t: 1

    signal cancelled
    signal fired(seconds: int, action: var)

    readonly property var modes: ["region", "window", "screen", "record"]
    readonly property var delays: [0, 3, 13]
    readonly property var capture: root.services?.capture ?? null

    property int mode: root.capture?.startWithVideo ? 3 : 0
    property int delay: 0
    property bool markup: false
    property bool letters: false // copy the text in it, not the picture
    property rect drag: Qt.rect(0, 0, 0, 0)
    readonly property real mx: area.mouseX
    readonly property real my: area.mouseY
    readonly property bool recording: root.mode === 3
    readonly property bool drawing: root.mode === 0 || root.recording
    readonly property var wins: root.windowsHere()
    readonly property var hover: root.wins.find(w => root.within(w, root.mx, root.my)) ?? null
    readonly property rect whole: Qt.rect(0, 0, root.width, root.height)
    readonly property rect none: Qt.rect(0, 0, 0, 0)
    readonly property rect sel: root.drawing ? root.drag : root.mode === 2 ? root.whole : root.hover ? root.hover : root.none
    readonly property real k: picture.sourceSize.width / Math.max(1, root.width)

    function tr(text: string): string {
        return root.services?.i18n?.tr(text) ?? text;
    }

    function within(r: rect, x: real, y: real): bool {
        return x >= r.x && x < r.x + r.width && y >= r.y && y < r.y + r.height;
    }

    function windowsHere(): list<rect> {
        const wm = root.services?.wm;
        const desk = Number(wm?.activeWorkspaceFor?.(root.screen.name)) || Number(wm?.activeWorkspaceId) || 1;
        return (wm?.toplevels ?? [])
            .filter(w => w && !w.isMinimized && w.monitor === root.screen.name && Number(w.workspaceId) === desk && w.width > 0 && w.height > 0)
            .sort((a, b) => Boolean(b.floating) - Boolean(a.floating))
            .map(w => root.cut(w.x - root.screen.x, w.y - root.screen.y, w.width, w.height));
    }

    function cut(x: real, y: real, w: real, h: real): rect {
        const left = Math.max(0, x), top = Math.max(0, y);
        return Qt.rect(left / root.s, top / root.s, (Math.min(root.screen.width, x + w) - left) / root.s, (Math.min(root.screen.height, y + h) - top) / root.s);
    }

    function setMarkup(on: bool): void {
        root.markup = on;
        root.letters = root.letters && !on;
    }

    function setLetters(on: bool): void {
        root.letters = on;
        root.markup = root.markup && !on;
    }

    function fire(): void {
        const r = root.sel.width > 2 && root.sel.height > 2 ? root.sel : root.whole;
        const x = Math.round(root.screen.x + r.x * root.s), y = Math.round(root.screen.y + r.y * root.s);
        const w = Math.round(r.width * root.s), h = Math.round(r.height * root.s);
        const capture = root.capture, sound = capture.sound, markup = root.markup, letters = root.letters;
        root.fired(root.delays[root.delay], root.recording ? () => capture.recordArea(x, y, w, h, sound) : letters ? () => capture.copyTextArea(x, y, w, h) : () => capture.screenshotArea(x, y, w, h, markup));
    }

    focus: true
    opacity: root.t
    Component.onCompleted: {
        if (root.capture?.startWithSound)
            root.capture.set("sound", true);
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape)
            root.cancelled();
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
            root.fire();
        else if (event.key === Qt.Key_Space)
            root.mode = 1;
        else if (event.key === Qt.Key_Tab)
            root.mode = (root.mode + 1) % 4;
        else if (event.key === Qt.Key_Backtab)
            root.mode = (root.mode + 3) % 4;
        else if (event.key === Qt.Key_T)
            root.delay = (root.delay + 1) % 3;
        else if (event.key === Qt.Key_E && !root.recording)
            root.setMarkup(!root.markup);
        else if (event.key === Qt.Key_S && root.recording)
            root.capture.set("sound", !root.capture.sound);
        else
            return;
        event.accepted = true;
    }

    ScreencopyView {
        id: still

        anchors.fill: parent
        captureSource: root.screen
        live: false
        onHasContentChanged: {
            if (!hasContent || picture.grabbed || picture.status === Image.Ready)
                return;
            const turned = (sourceSize.width > sourceSize.height) !== (width > height);
            const size = turned ? Qt.size(sourceSize.height, sourceSize.width) : sourceSize;
            grabToImage(result => {
                picture.grabbed = result;
                picture.source = result.url;
            }, size);
        }
    }

    Item {
        id: shade

        readonly property color tone: Theme.fade(Theme.bg, root.sel.width ? 0.74 : 0.35)
        readonly property rect r: root.sel.width ? root.sel : root.none

        anchors.fill: parent

        Rectangle { width: parent.width; height: shade.r.y; color: shade.tone }
        Rectangle { y: shade.r.y + shade.r.height; width: parent.width; height: parent.height - y; color: shade.tone }
        Rectangle { y: shade.r.y; width: shade.r.x; height: shade.r.height; color: shade.tone }
        Rectangle { x: shade.r.x + shade.r.width; y: shade.r.y; width: parent.width - x; height: shade.r.height; color: shade.tone }
    }

    Dots { visible: area.containsMouse; y: Math.round(root.my) - 4; width: parent.width; height: 8; opacity: 0.5 }
    Dots { visible: area.containsMouse; x: Math.round(root.mx) - 4; width: 8; height: parent.height; opacity: 0.5 }

    Item {
        id: frame

        visible: root.sel.width > 0
        x: root.sel.x
        y: root.sel.y
        width: root.sel.width
        height: root.sel.height

        Rectangle { anchors.fill: parent; color: "transparent"; border { width: 1; color: Theme.fg } }
        Repeater {
            model: 2

            Item {
                id: third

                required property int index

                anchors.fill: parent

                Dots { x: parent.width * (third.index + 1) / 3 - 4; width: 8; height: parent.height; opacity: 0.3 }
                Dots { y: parent.height * (third.index + 1) / 3 - 4; width: parent.width; height: 8; opacity: 0.3 }
            }
        }
        Repeater {
            model: 4

            Rectangle {
                required property int index

                x: (index % 2 ? frame.width : 0) - 6
                y: (index > 1 ? frame.height : 0) - 6
                width: 12
                height: 12
                radius: 6
                color: Theme.fg
            }
        }

        Item {
            y: frame.y > 70 ? -height - 18 : 18
            width: parent.width
            height: dims.height

            Row {
                x: 2
                anchors.bottom: parent.bottom
                spacing: 10

                Rectangle { visible: root.recording; anchors.verticalCenter: parent.verticalCenter; width: 10; height: 10; radius: 5; color: Theme.accent }
                Lb { text: root.tr(root.modes[root.mode]); color: Theme.fg }
            }
            Row {
                anchors { right: parent.right; rightMargin: 2 }
                spacing: 14

                Lb { visible: frame.width > 420; anchors.bottom: parent.bottom; text: `${Math.round(root.sel.width * root.k)}×${Math.round(root.sel.height * root.k)} px` }
                Num { id: dims; visible: frame.width > 220; text: `${Math.round(root.sel.width * root.s)}×${Math.round(root.sel.height * root.s)}` }
            }
        }
    }

    Item {
        id: loupe

        readonly property int px: Math.floor(root.mx * root.k)
        readonly property int py: Math.floor(root.my * root.k)
        readonly property int zoom: 12

        visible: area.containsMouse && picture.status === Image.Ready
        x: root.mx + 24 + width > root.width ? root.mx - 24 - width : root.mx + 24
        y: root.my + 24 + height > root.height ? root.my - 24 - height : root.my + 24
        width: 180
        height: 240

        Canvas {
            id: picker

            property string hex: "#000000"

            width: 8
            height: 8
            opacity: 0
            onPaint: {
                if (picture.status !== Image.Ready)
                    return;
                const ctx = getContext("2d");
                ctx.drawImage(picture, loupe.px, loupe.py, 1, 1, 0, 0, 8, 8);
                const d = ctx.getImageData(4, 4, 1, 1).data;
                picker.hex = "#" + [d[0], d[1], d[2]].map(v => v.toString(16).padStart(2, "0")).join("").toUpperCase();
            }

            Connections {
                target: loupe

                function onPxChanged(): void {
                    picker.requestPaint();
                }
                function onPyChanged(): void {
                    picker.requestPaint();
                }
            }
        }

        Rectangle { x: 6; y: 6; width: 168; height: 168; radius: 84; color: Theme.bg }
        Item {
            x: 12
            y: 12
            width: 13 * loupe.zoom
            height: 13 * loupe.zoom
            layer.enabled: true
            layer.effect: Dm { step: loupe.zoom; circle: true }

            Image {
                id: picture

                property var grabbed: null

                smooth: false
                width: sourceSize.width * loupe.zoom
                height: sourceSize.height * loupe.zoom
                x: (6 - loupe.px) * loupe.zoom
                y: (6 - loupe.py) * loupe.zoom
                onStatusChanged: {
                    if (status === Image.Ready && grabbed) {
                        grabbed.destroy();
                        grabbed = null;
                    }
                    picker.requestPaint();
                }
            }
        }
        Rectangle { x: 80; y: 80; width: 20; height: 20; radius: 10; color: "transparent"; border { width: 1.5; color: Theme.fg } }
        Ring { width: 180; height: 180; n: 48; dot: 3 }

        Pill {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
            height: 44
            pad: 18
            spacing: 12

            Num { anchors.verticalCenter: parent.verticalCenter; text: `${Math.round(root.mx * root.s)} · ${Math.round(root.my * root.s)}`; font.pixelSize: 26 }
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; radius: 6; color: picker.hex; border { width: 1; color: Theme.s3 } }
            Lb { anchors.verticalCenter: parent.verticalCenter; text: picker.hex; px: 11 }
        }
    }

    MouseArea {
        id: area

        property point from
        property rect before

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.CrossCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPositionChanged: mouse => {
            if (!(pressedButtons & Qt.LeftButton) || !root.drawing)
                return;
            const x = Math.max(0, Math.min(root.width, mouse.x)), y = Math.max(0, Math.min(root.height, mouse.y));
            root.drag = Qt.rect(Math.min(from.x, x), Math.min(from.y, y), Math.abs(x - from.x), Math.abs(y - from.y));
        }
        onPressed: mouse => {
            if (mouse.button === Qt.RightButton) {
                root.cancelled();
            } else if (root.drawing) {
                area.from = Qt.point(mouse.x, mouse.y);
                area.before = root.drag;
                root.drag = Qt.rect(mouse.x, mouse.y, 0, 0);
            } else if (root.sel.width > 0) {
                root.fire();
            }
        }
        onReleased: mouse => {
            const onlyClicked = root.drag.width < 4 && root.drag.height < 4;
            if (mouse.button !== Qt.LeftButton || !root.drawing || !onlyClicked)
                return;
            const again = root.within(area.before, mouse.x, mouse.y);
            root.drag = again ? area.before : root.none;
            if (again)
                root.fire();
        }
    }

    Column {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 44 - 24 * (1 - root.t) }
        spacing: 12

        Pill {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6

            Repeater {
                model: root.modes

                Chip {
                    required property string modelData
                    required property int index

                    text: root.tr(modelData)
                    on: index === root.mode
                    onTapped: root.mode = index
                }
            }
            Item { width: 18; height: 36; Rectangle { anchors.centerIn: parent; width: 4; height: 4; radius: 2; color: Theme.mute } }
            Chip {
                text: root.delay ? `${root.delays[root.delay]}s` : root.tr("timer")
                on: root.delay > 0
                onTapped: root.delay = (root.delay + 1) % 3
            }
            Chip {
                visible: !root.recording
                text: root.tr("markup")
                on: root.markup
                onTapped: root.setMarkup(!root.markup)
            }
            Chip {
                visible: !root.recording && root.capture?.canReadText === true
                text: root.tr("copy text")
                on: root.letters
                onTapped: root.setLetters(!root.letters)
            }
            Chip {
                visible: root.recording
                text: root.tr("audio")
                on: root.capture?.sound === true
                onTapped: root.capture.set("sound", !root.capture.sound)
            }
            Chip {
                text: root.tr("pick")
                onTapped: {
                    const capture = root.capture;
                    root.fired(0, () => capture.colorPicker());
                }
            }
        }
        Pill {
            anchors.horizontalCenter: parent.horizontalCenter
            height: 36
            pad: 22
            spacing: 28

            Repeater {
                model: [root.tr("drag select"), root.tr("space window"), root.tr("tab mode"), root.tr("t timer"), root.tr("↵ capture"), root.tr("esc cancel")]

                Lb {
                    required property string modelData

                    text: modelData
                    px: 10
                }
            }
        }
    }
}
