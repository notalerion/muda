// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/shot/Shot.qml, its aim (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.pieces
import "../../../styles/nothing/glyph"

Stage {
    id: root

    required property var services
    property real t: 1

    signal cancelled
    signal fired(action: var)

    readonly property var modes: ["region", "window", "screen", "record"]
    readonly property var capture: root.services?.capture ?? null

    property int mode: root.capture?.startWithVideo ? 3 : 0
    property bool markup: false
    property bool letters: false // copy the text in it, not the picture
    property bool scrolls: false
    property rect drag: Snip.NONE
    readonly property real mx: area.mouseX
    readonly property real my: area.mouseY
    readonly property bool recording: root.mode === 3
    readonly property bool drawing: root.mode === 0 || root.recording
    readonly property var wins: Snip.windowsOn(root.services.wm, root.screen).map(w => Snip.scaled(w, 1 / root.s))
    readonly property var hover: root.wins.find(w => Snip.has(w, root.mx, root.my)) ?? null
    readonly property rect whole: Qt.rect(0, 0, root.width, root.height)
    readonly property rect sel: root.drawing ? root.drag : root.mode === 2 ? root.whole : root.hover ?? Snip.NONE
    readonly property real k: picture.sourceSize.width / Math.max(1, root.width)

    function tr(text: string): string {
        return root.services?.i18n?.tr(text) ?? text;
    }

    function setMarkup(on: bool): void {
        root.markup = on;
        root.letters = root.letters && !on;
    }

    function setLetters(on: bool): void {
        root.letters = on;
        root.markup = root.markup && !on;
        root.scrolls = root.scrolls && !on;
    }

    function setScrolls(on: bool): void {
        root.scrolls = on;
        root.letters = root.letters && !on;
    }

    function fire(): void {
        const r = root.sel.width > 2 && root.sel.height > 2 ? root.sel : root.whole;
        const { x, y, width, height } = Snip.onDesktop(Snip.scaled(r, root.s), root.screen);
        const capture = root.capture, markup = root.markup;
        if (root.recording)
            return root.fired(() => capture.recordArea(x, y, width, height, false));
        if (root.scrolls)
            return root.fired(() => capture.longArea(x, y, width, height, markup));
        const stills = capture.takeStills();
        root.fired(root.letters ? () => capture.copyTextArea(x, y, width, height, stills) : () => capture.screenshotArea(x, y, width, height, markup, null, stills));
    }

    function wait(seconds: int): void {
        const capture = root.capture, name = root.screen.name;
        root.fired(() => capture.wait(seconds, name));
    }

    focus: true
    opacity: root.t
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
        else if (event.key === Qt.Key_T && !root.recording)
            root.wait(root.capture.secondsToWait[0]);
        else if (event.key === Qt.Key_E && !root.recording)
            root.setMarkup(!root.markup);
        else if (event.key === Qt.Key_S && root.recording)
            root.capture.set("sound", !root.capture.sound);
        else
            return;
        event.accepted = true;
    }

    ScreenStill {
        id: still

        anchors.fill: parent
        screen: root.screen
        stills: root.capture?.stills ?? []
        onFileChanged: picture.source = `file://${still.file}`
        onHasContentChanged: {
            if (!hasContent || file !== "" || picture.grabbed || picture.status === Image.Ready)
                return;
            const turned = (sourceSize.width > sourceSize.height) !== (width > height);
            const size = turned ? Qt.size(sourceSize.height, sourceSize.width) : sourceSize;
            grabToImage(result => {
                picture.grabbed = result;
                picture.source = result.url;
            }, size);
        }
    }

    Cutout {
        anchors.fill: parent
        tone: Theme.fade(Theme.bg, root.sel.width ? 0.74 : 0.35)
        hole: root.sel.width ? root.sel : Snip.NONE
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
            root.drag = Snip.between(area.from, Snip.inside(Qt.point(mouse.x, mouse.y), root));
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
            const again = Snip.has(area.before, mouse.x, mouse.y);
            root.drag = again ? area.before : Snip.NONE;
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
            Repeater {
                model: root.recording ? [] : root.capture?.secondsToWait ?? []

                Chip {
                    required property int modelData

                    text: root.tr("in %1s").arg(modelData)
                    onTapped: root.wait(modelData)
                }
            }
            Chip {
                visible: !root.recording
                text: root.tr("markup")
                on: root.markup
                onTapped: root.setMarkup(!root.markup)
            }
            Chip {
                visible: !root.recording
                text: root.tr("long")
                on: root.scrolls
                onTapped: root.setScrolls(!root.scrolls)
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
                    root.fired(() => capture.colorPicker());
                }
            }
        }
        Pill {
            anchors.horizontalCenter: parent.horizontalCenter
            height: 36
            pad: 22
            spacing: 28

            Repeater {
                model: [root.tr("drag select"), root.tr("space window"), root.tr("tab mode"), root.tr("t in 3s"), root.tr("↵ capture"), root.tr("esc cancel")]

                Lb {
                    required property string modelData

                    text: modelData
                    px: 10
                }
            }
        }
    }
}
