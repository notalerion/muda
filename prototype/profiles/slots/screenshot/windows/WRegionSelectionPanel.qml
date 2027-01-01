// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (modules/waffle/screenSnip/WRegionSelectionPanel.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.pieces
import "../../../styles/windows"

Item {
    id: root

    required property var services
    required property ShellScreen screen

    readonly property var capture: root.services.capture

    // Nothing of ours is drawn before the still picture is taken, or it would be in it
    property bool frozen: false

    property bool dragging: false
    property rect drag: Snip.NONE
    property var outline: []
    property rect area: Snip.NONE

    readonly property bool marked: root.area.width > 0
    readonly property bool canStart: bar.video && (root.marked || root.capture.useObs)
    readonly property var textLines: bar.letters && root.marked ? root.capture.textLines : []
    readonly property rect whole: Qt.rect(0, 0, root.width, root.height)
    readonly property var windows: bar.mode === "window" ? Snip.windowsOn(root.services.wm, root.screen) : []
    readonly property rect pointed: mouse.containsMouse ? root.windows.find(w => Snip.has(w, mouse.mouseX, mouse.mouseY)) ?? Snip.NONE : Snip.NONE
    readonly property rect shown: root.dragging ? root.drag : root.marked ? root.area : bar.mode === "full-screen" ? root.whole : root.pointed

    signal cancelled
    signal fired(action: var)

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    function forget(): void {
        root.area = Snip.NONE;
    }

    function take(area: rect, points: var): void {
        if (bar.letters)
            return root.read(area);
        if (bar.video) {
            root.area = area;
            return;
        }
        const capture = root.capture, markup = bar.markup, at = Snip.onDesktop(area, root.screen);
        if (bar.mode === "long")
            return root.fired(() => capture.longArea(at.x, at.y, at.width, at.height, markup));
        const stills = root.capture.takeStills();
        root.fired(() => capture.screenshotArea(at.x, at.y, at.width, at.height, markup, points, stills));
    }

    function read(area: rect): void {
        const file = root.capture.newTextFile();
        root.area = area;
        still.grabToImage(result => {
            const saved = result.saveToFile(file);
            result.destroy();
            if (saved)
                root.capture.readText(file, area.x / root.width, area.y / root.height, area.width / root.width, area.height / root.height);
        }, still.sourceSize.width > 0 ? still.sourceSize : Qt.size(still.width, still.height));
    }

    function takeOutline(): void {
        const points = root.outline;
        root.outline = [];
        if (points.length < 3)
            return;
        const area = Snip.around(points);
        if (area.width >= 4 && area.height >= 4)
            root.take(area, points.map(p => [Math.round(p.x - area.x), Math.round(p.y - area.y)]));
    }

    // The panel is gone when the recording begins: only plain values
    function record(): void {
        if (!root.canStart)
            return;
        const capture = root.capture, at = Snip.onDesktop(root.marked ? root.area : root.whole, root.screen);
        root.fired(() => capture.recordArea(at.x, at.y, at.width, at.height, false));
    }

    focus: true
    Component.onCompleted: {
        root.forceActiveFocus();
        bar.setVideo(root.capture.startWithVideo);
    }

    Connections {
        target: root.capture

        function onCodesRead(): void {
            root.cancelled();
        }
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape)
            root.cancelled();
        else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && root.canStart)
            root.record();
        else if (event.key === Qt.Key_E && (event.modifiers & Qt.ControlModifier))
            bar.markup = !bar.markup;
        else
            return;
        event.accepted = true;
    }

    ScreenStill {
        id: still

        anchors.fill: parent
        screen: root.screen
        stills: root.capture.stills
        onHasContentChanged: root.frozen = root.frozen || still.hasContent
    }

    // No event says that a still picture never comes: then the tool works over the live screen
    Timer {
        interval: 600
        running: !root.frozen
        onTriggered: root.frozen = true
    }

    MouseArea {
        id: mouse

        property point from

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: ["rectangle", "long", "freeform"].includes(bar.mode) ? Qt.CrossCursor : Qt.PointingHandCursor

        onPressed: event => {
            if (event.button === Qt.RightButton)
                return root.cancelled();
            mouse.from = Qt.point(event.x, event.y);
            if (bar.mode === "freeform") {
                root.outline = [mouse.from];
            } else if (["rectangle", "long"].includes(bar.mode)) {
                if (bar.letters)
                    root.forget();
                root.drag = Snip.NONE;
                root.dragging = true;
            }
        }
        onPositionChanged: event => {
            const to = Snip.inside(Qt.point(event.x, event.y), root);
            const last = root.outline[root.outline.length - 1];
            if (root.dragging)
                root.drag = Snip.rounded(Snip.between(mouse.from, to));
            else if (last && Math.hypot(to.x - last.x, to.y - last.y) >= 3)
                root.outline = [...root.outline, to];
        }
        onReleased: event => {
            if (event.button !== Qt.LeftButton)
                return;
            if (bar.mode === "freeform") {
                root.takeOutline();
            } else if (bar.mode === "full-screen") {
                root.take(Snip.rounded(root.whole), null);
            } else if (bar.mode === "window") {
                if (root.pointed.width > 0)
                    root.take(root.pointed, null);
            } else if (root.dragging) {
                root.dragging = false;
                if (root.drag.width >= 4 && root.drag.height >= 4)
                    root.take(root.drag, null);
            }
        }
    }

    WRectangularSelection {
        anchors.fill: parent
        shown: root.frozen
        visible: root.outline.length < 2
        area: root.shown
    }

    Shape {
        anchors.fill: parent
        visible: root.outline.length > 1
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: -1
            fillColor: ColorUtils.transparentize("#000000", 0.4)
            fillRule: ShapePath.OddEvenFill

            PathMultiline {
                paths: [[Qt.point(0, 0), Qt.point(root.width, 0), Qt.point(root.width, root.height), Qt.point(0, root.height), Qt.point(0, 0)], [...root.outline, ...root.outline.slice(0, 1)]]
            }
        }
        ShapePath {
            strokeWidth: 2
            strokeColor: "#FFFFFF"
            fillColor: "transparent"

            PathPolyline {
                path: root.outline
            }
        }
    }

    // The lines of text that were found
    Repeater {
        model: root.textLines

        Rectangle {
            required property var modelData

            x: modelData.x * root.width - 2
            y: modelData.y * root.height - 2
            width: modelData.w * root.width + 4
            height: modelData.h * root.height + 4
            radius: 2
            color: ColorUtils.transparentize(Looks.colors.accent, 0.65)
        }
    }

    // What the text extractor has to say, and its one button
    Rectangle {
        visible: bar.letters && root.frozen
        anchors {
            horizontalCenter: bar.horizontalCenter
            top: bar.bottom
            topMargin: 8
        }
        width: said.implicitWidth + 16
        height: 48
        radius: Looks.radius.large
        color: Looks.colors.bg0Base
        border.width: 1
        border.color: Looks.colors.bg2Border

        Row {
            id: said

            anchors.centerIn: parent
            spacing: 8

            WText {
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: 8
                rightPadding: 8
                visible: root.textLines.length === 0
                font.pixelSize: Looks.text(14)
                color: Looks.colors.fg
                text: !root.capture.canReadText ? root.tr("Text extractor needs the program tesseract")
                    : !root.marked ? root.tr("Select the area with the text")
                    : root.capture.textBusy ? root.tr("Reading the text")
                    : root.capture.textFailed ? root.tr("The text could not be read")
                    : root.tr("No text found")
            }

            WToolbarButton {
                visible: root.textLines.length > 0
                implicitWidth: copyWords.implicitWidth + 24
                onClicked: {
                    root.capture.copyText(root.textLines.map(l => l.text).join("\n"));
                    root.cancelled();
                }

                contentItem: Item {
                    WText {
                        id: copyWords

                        anchors.centerIn: parent
                        font.pixelSize: Looks.text(14)
                        color: Looks.colors.fg
                        text: root.tr("Copy all text")
                    }
                }
            }
        }
    }

    SnipToolbar {
        id: bar

        visible: root.frozen
        anchors {
            horizontalCenter: parent.horizontalCenter
            top: parent.top
            topMargin: 16
        }
        services: root.services
        canStart: root.canStart
        onVideoChanged: root.forget()
        onLettersChanged: root.forget()
        onModeChanged: root.forget()
        onMenuClosed: root.forceActiveFocus()
        onStarted: root.record()
        onWaitAsked: seconds => {
            const capture = root.capture, name = root.screen.name;
            root.fired(() => capture.wait(seconds, name));
        }
        onColourAsked: {
            const capture = root.capture;
            root.fired(() => capture.colorPicker());
        }
        onClosed: root.cancelled()
    }
}
