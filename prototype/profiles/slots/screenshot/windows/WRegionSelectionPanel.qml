// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (modules/waffle/screenSnip/WRegionSelectionPanel.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import "../../../styles/windows"

Item {
    id: panelRoot

    required property var services
    property ShellScreen targetScreen: null

    signal closeRequested()
    signal deferredActionRequested(action: var)

    // 0 = Image, 1 = Video
    property int mediaType: 0
    // 0 = Rectangle, 1 = Window, 2 = Full screen, 3 = Freeform
    property int selectionMode: 0
    // Reads the text of an area and stays open to copy it
    property bool textMode: false
    property rect textArea: Qt.rect(0, 0, 0, 0)
    readonly property bool textRead: panelRoot.textArea.width > 0
    readonly property var textLines: panelRoot.textRead ? panelRoot.services?.capture?.textLines ?? [] : []
    // The outline drawn in freeform mode
    property var outline: []
    property bool annotate: false
    // Video: the chosen area waits for Start, and can be drawn again
    property rect recordArea: Qt.rect(0, 0, 0, 0)
    readonly property bool recordReady: panelRoot.mediaType === 1 && (panelRoot.recordArea.width > 0 || Boolean(panelRoot.services?.capture?.useObs))

    // Nothing of ours is drawn before the still picture is taken, or it would be in it
    property bool frozen: false

    property bool dragging: false
    property real dragStartX: 0
    property real dragStartY: 0
    property real dragEndX: 0
    property real dragEndY: 0

    readonly property string screenName: panelRoot.targetScreen ? panelRoot.targetScreen.name : ""
    readonly property real screenX: panelRoot.targetScreen ? panelRoot.targetScreen.x : 0
    readonly property real screenY: panelRoot.targetScreen ? panelRoot.targetScreen.y : 0

    readonly property int activeWorkspaceId: {
        const wm = panelRoot.services?.wm;
        if (!wm)
            return 1;
        if (wm.activeWorkspaceFor && panelRoot.screenName !== "") {
            const perMon = Number(wm.activeWorkspaceFor(panelRoot.screenName));
            if (perMon > 0)
                return perMon;
        }
        return Math.max(1, Number(wm.activeWorkspaceId) || 1);
    }

    readonly property var screenWindows: {
        const list = panelRoot.services?.wm?.toplevels ?? [];
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const item = list[i];
            if (!item || item.isMinimized)
                continue;
            const mon = String(item.monitor ?? "");
            if (panelRoot.screenName !== "" && mon !== "" && mon !== panelRoot.screenName)
                continue;
            if (Number(item.workspaceId) !== panelRoot.activeWorkspaceId)
                continue;
            out.push(item);
        }
        out.sort((a, b) => (a.floating === b.floating ? 0 : (a.floating ? -1 : 1)));
        return out;
    }

    readonly property var hoveredWindow: {
        if (panelRoot.selectionMode !== 1 || !dragArea.containsMouse)
            return null;
        const mx = dragArea.mouseX;
        const my = dragArea.mouseY;
        const wins = panelRoot.screenWindows;
        for (let i = 0; i < wins.length; i++) {
            const w = wins[i];
            const lx = (Number(w.x) || 0) - panelRoot.screenX;
            const ly = (Number(w.y) || 0) - panelRoot.screenY;
            const lw = Number(w.width) || 0;
            const lh = Number(w.height) || 0;
            if (lw > 0 && lh > 0 && mx >= lx && mx <= lx + lw && my >= ly && my <= ly + lh)
                return w;
        }
        return null;
    }

    readonly property int selectionX: {
        if (panelRoot.recordArea.width > 0 && !panelRoot.dragging)
            return panelRoot.recordArea.x;
        if (panelRoot.textRead)
            return panelRoot.textArea.x;
        if (panelRoot.selectionMode === 2)
            return 0;
        if (panelRoot.selectionMode === 1) {
            if (!panelRoot.hoveredWindow)
                return 0;
            return Math.max(0, Math.round((Number(panelRoot.hoveredWindow.x) || 0) - panelRoot.screenX));
        }
        return panelRoot.dragging ? Math.round(Math.min(panelRoot.dragStartX, panelRoot.dragEndX)) : 0;
    }

    readonly property int selectionY: {
        if (panelRoot.recordArea.width > 0 && !panelRoot.dragging)
            return panelRoot.recordArea.y;
        if (panelRoot.textRead)
            return panelRoot.textArea.y;
        if (panelRoot.selectionMode === 2)
            return 0;
        if (panelRoot.selectionMode === 1) {
            if (!panelRoot.hoveredWindow)
                return 0;
            return Math.max(0, Math.round((Number(panelRoot.hoveredWindow.y) || 0) - panelRoot.screenY));
        }
        return panelRoot.dragging ? Math.round(Math.min(panelRoot.dragStartY, panelRoot.dragEndY)) : 0;
    }

    readonly property int selectionWidth: {
        if (panelRoot.recordArea.width > 0 && !panelRoot.dragging)
            return panelRoot.recordArea.width;
        if (panelRoot.textRead)
            return panelRoot.textArea.width;
        if (panelRoot.selectionMode === 2)
            return Math.round(panelRoot.width);
        if (panelRoot.selectionMode === 1) {
            if (!panelRoot.hoveredWindow)
                return 0;
            return Math.max(0, Math.min(Math.round(panelRoot.width) - panelRoot.selectionX, Math.round(Number(panelRoot.hoveredWindow.width) || 0)));
        }
        return panelRoot.dragging ? Math.round(Math.abs(panelRoot.dragEndX - panelRoot.dragStartX)) : 0;
    }

    readonly property int selectionHeight: {
        if (panelRoot.recordArea.width > 0 && !panelRoot.dragging)
            return panelRoot.recordArea.height;
        if (panelRoot.textRead)
            return panelRoot.textArea.height;
        if (panelRoot.selectionMode === 2)
            return Math.round(panelRoot.height);
        if (panelRoot.selectionMode === 1) {
            if (!panelRoot.hoveredWindow)
                return 0;
            return Math.max(0, Math.min(Math.round(panelRoot.height) - panelRoot.selectionY, Math.round(Number(panelRoot.hoveredWindow.height) || 0)));
        }
        return panelRoot.dragging ? Math.round(Math.abs(panelRoot.dragEndY - panelRoot.dragStartY)) : 0;
    }

    function tr(text: string): string {
        return panelRoot.services?.i18n ? panelRoot.services.i18n.tr(text) : text;
    }

    function toggleTextMode(): void {
        panelRoot.textMode = !panelRoot.textMode;
        panelRoot.textArea = Qt.rect(0, 0, 0, 0);
        panelRoot.mediaType = 0;
        panelRoot.selectionMode = 0;
    }

    function readArea(x: int, y: int, w: int, h: int): void {
        const cap = panelRoot.services?.capture;
        const file = cap?.newTextFile() ?? "";
        const picture = still.item as ScreencopyView;
        if (file === "" || !picture)
            return;
        panelRoot.textArea = Qt.rect(x, y, w, h);
        const size = picture.sourceSize.width > 0 ? picture.sourceSize : Qt.size(picture.width, picture.height);
        picture.grabToImage(result => {
            const saved = result.saveToFile(file);
            result.destroy();
            if (saved)
                cap.readText(file, x / panelRoot.width, y / panelRoot.height, w / panelRoot.width, h / panelRoot.height);
        }, size);
    }

    function captureOutline(): void {
        const points = panelRoot.outline;
        panelRoot.outline = [];
        const xs = points.map(p => p.x);
        const ys = points.map(p => p.y);
        const x = Math.floor(Math.min(...xs));
        const y = Math.floor(Math.min(...ys));
        const w = Math.ceil(Math.max(...xs)) - x;
        const h = Math.ceil(Math.max(...ys)) - y;
        if (points.length > 2 && w >= 4 && h >= 4)
            panelRoot.triggerCapture(x, y, w, h, false, points.map(p => [Math.round(p.x - x), Math.round(p.y - y)]));
    }

    function triggerCapture(x: int, y: int, w: int, h: int, isFullscreen: bool, points: var): void {
        if (w <= 0 || h <= 0)
            return;
        const cap = panelRoot.services?.capture;
        if (!cap) {
            panelRoot.closeRequested();
            return;
        }
        if (panelRoot.mediaType === 1) {
            panelRoot.recordArea = Qt.rect(x, y, w, h);
            return;
        }
        const gx = Math.round(panelRoot.screenX + x);
        const gy = Math.round(panelRoot.screenY + y);
        const gw = Math.round(w);
        const gh = Math.round(h);
        const edit = Boolean(panelRoot.annotate);

        panelRoot.deferredActionRequested(() => {
            if (typeof cap.screenshotArea === "function")
                cap.screenshotArea(gx, gy, gw, gh, edit, points);
            else if (typeof cap.screenshot === "function")
                cap.screenshot(isFullscreen ? "screen" : "region");
        });
    }

    function startRecording(): void {
        const cap = panelRoot.services?.capture;
        const a = panelRoot.recordArea;
        if (!cap || !panelRoot.recordReady)
            return;
        const all = a.width <= 0 || (a.width >= Math.round(panelRoot.width) && a.height >= Math.round(panelRoot.height));
        // The panel is gone when this runs: only plain values
        const name = panelRoot.screenName;
        const x = Math.round(panelRoot.screenX + a.x);
        const y = Math.round(panelRoot.screenY + a.y);
        const w = Math.round(a.width);
        const h = Math.round(a.height);
        panelRoot.deferredActionRequested(() => {
            if (all)
                cap.startRecording(name, false);
            else
                cap.recordArea(x, y, w, h, false);
        });
    }

    onMediaTypeChanged: panelRoot.recordArea = Qt.rect(0, 0, 0, 0)
    onSelectionModeChanged: panelRoot.recordArea = Qt.rect(0, 0, 0, 0)

    focus: true
    Component.onCompleted: {
        panelRoot.forceActiveFocus();
        const cap = panelRoot.services?.capture;
        panelRoot.mediaType = cap?.startWithVideo ? 1 : 0;
        if (cap?.startWithSound && !cap.sound)
            cap.set("sound", true);
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            panelRoot.closeRequested();
            event.accepted = true;
        } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && panelRoot.recordReady) {
            panelRoot.startRecording();
            event.accepted = true;
        } else if (event.key === Qt.Key_E && (event.modifiers & Qt.ControlModifier)) {
            panelRoot.annotate = !panelRoot.annotate;
            event.accepted = true;
        }
    }

    Loader {
        id: still

        anchors.fill: parent
        active: panelRoot.targetScreen !== null

        sourceComponent: ScreencopyView {
            captureSource: panelRoot.targetScreen
            live: false
            onHasContentChanged: panelRoot.frozen = panelRoot.frozen || hasContent
        }
    }

    // Without a still picture the tool works over the live screen
    Timer {
        interval: 600
        running: !panelRoot.frozen
        onTriggered: panelRoot.frozen = true
    }

    MouseArea {
        id: dragArea

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: panelRoot.selectionMode === 0 || panelRoot.selectionMode === 3 ? Qt.CrossCursor : Qt.PointingHandCursor

        onPressed: mouse => {
            if (mouse.button === Qt.RightButton) {
                panelRoot.closeRequested();
                return;
            }
            if (panelRoot.selectionMode === 3) {
                panelRoot.outline = [Qt.point(mouse.x, mouse.y)];
                return;
            }
            if (panelRoot.selectionMode === 0) {
                panelRoot.textArea = Qt.rect(0, 0, 0, 0);
                panelRoot.dragging = true;
                panelRoot.dragStartX = mouse.x;
                panelRoot.dragStartY = mouse.y;
                panelRoot.dragEndX = mouse.x;
                panelRoot.dragEndY = mouse.y;
            }
        }

        onPositionChanged: mouse => {
            if (panelRoot.outline.length > 0) {
                const last = panelRoot.outline[panelRoot.outline.length - 1];
                const next = Qt.point(Math.max(0, Math.min(panelRoot.width, mouse.x)), Math.max(0, Math.min(panelRoot.height, mouse.y)));
                if (Math.hypot(next.x - last.x, next.y - last.y) >= 3)
                    panelRoot.outline = panelRoot.outline.concat([next]);
                return;
            }
            if (panelRoot.dragging && panelRoot.selectionMode === 0) {
                panelRoot.dragEndX = Math.max(0, Math.min(panelRoot.width, mouse.x));
                panelRoot.dragEndY = Math.max(0, Math.min(panelRoot.height, mouse.y));
            }
        }

        onReleased: mouse => {
            if (mouse.button !== Qt.LeftButton)
                return;
            if (panelRoot.selectionMode === 3) {
                panelRoot.captureOutline();
                return;
            }
            if (panelRoot.selectionMode === 2) {
                panelRoot.triggerCapture(0, 0, Math.round(panelRoot.width), Math.round(panelRoot.height), true, null);
                return;
            }
            if (panelRoot.selectionMode === 1) {
                if (panelRoot.selectionWidth > 0 && panelRoot.selectionHeight > 0)
                    panelRoot.triggerCapture(panelRoot.selectionX, panelRoot.selectionY, panelRoot.selectionWidth, panelRoot.selectionHeight, false, null);
                return;
            }
            if (panelRoot.dragging) {
                const rx = panelRoot.selectionX;
                const ry = panelRoot.selectionY;
                const rw = panelRoot.selectionWidth;
                const rh = panelRoot.selectionHeight;
                panelRoot.dragging = false;
                if (rw >= 4 && rh >= 4) {
                    if (panelRoot.textMode)
                        panelRoot.readArea(rx, ry, rw, rh);
                    else
                        panelRoot.triggerCapture(rx, ry, rw, rh, false, null);
                }
            }
        }
    }

    WRectangularSelection {
        z: 1
        anchors.fill: parent
        shown: panelRoot.frozen
        visible: panelRoot.outline.length < 2
        regionX: panelRoot.selectionX
        regionY: panelRoot.selectionY
        regionWidth: panelRoot.selectionWidth
        regionHeight: panelRoot.selectionHeight
    }

    // Freeform: everything outside the outline stays dimmed
    Shape {
        z: 1
        anchors.fill: parent
        visible: panelRoot.outline.length > 1
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: -1
            fillColor: ColorUtils.transparentize("#000000", 0.4)
            fillRule: ShapePath.OddEvenFill

            PathMultiline {
                paths: [[Qt.point(0, 0), Qt.point(panelRoot.width, 0), Qt.point(panelRoot.width, panelRoot.height), Qt.point(0, panelRoot.height), Qt.point(0, 0)], panelRoot.outline.concat(panelRoot.outline.slice(0, 1))]
            }
        }
        ShapePath {
            strokeWidth: 2
            strokeColor: "#FFFFFF"
            fillColor: "transparent"

            PathPolyline {
                path: panelRoot.outline
            }
        }
    }

    // The lines of text that were found
    Repeater {
        model: panelRoot.textLines

        Rectangle {
            required property var modelData

            z: 2
            x: modelData.x * panelRoot.width - 2
            y: modelData.y * panelRoot.height - 2
            width: modelData.w * panelRoot.width + 4
            height: modelData.h * panelRoot.height + 4
            radius: 2
            color: ColorUtils.transparentize(Looks.colors.accent, 0.65)
        }
    }

    // What the text extractor has to say, and its one button
    Rectangle {
        id: textPane

        readonly property var capture: panelRoot.services?.capture ?? null

        z: 3
        visible: panelRoot.textMode && panelRoot.frozen
        anchors {
            horizontalCenter: toolbar.horizontalCenter
            top: toolbar.bottom
            topMargin: 8
        }
        width: textPaneRow.implicitWidth + 16
        height: 48
        radius: Looks.radius.large
        color: Looks.colors.bg0Base
        border.width: 1
        border.color: Looks.colors.bg2Border

        Row {
            id: textPaneRow

            anchors.centerIn: parent
            spacing: 8

            WText {
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: 8
                rightPadding: 8
                visible: panelRoot.textLines.length === 0
                font.pixelSize: 14
                color: Looks.colors.fg
                text: !textPane.capture?.canReadText ? panelRoot.tr("Text extractor needs the program tesseract")
                    : !panelRoot.textRead ? panelRoot.tr("Select the area with the text")
                    : textPane.capture.textBusy ? panelRoot.tr("Reading the text")
                    : textPane.capture.textFailed ? panelRoot.tr("The text could not be read")
                    : panelRoot.tr("No text found")
            }

            WToolbarButton {
                id: copyAllBtn

                visible: panelRoot.textLines.length > 0
                implicitWidth: copyAllText.implicitWidth + 24
                implicitHeight: 32
                onClicked: {
                    textPane.capture.copyText(panelRoot.textLines.map(l => l.text).join("\n"));
                    panelRoot.closeRequested();
                }

                contentItem: Item {
                    WText {
                        id: copyAllText

                        anchors.centerIn: parent
                        font.pixelSize: 14
                        color: Looks.colors.fg
                        text: panelRoot.tr("Copy all text")
                    }
                }
            }
        }
    }

    // Floating Windows 11 Snipping Tool overlay bar: 48px height, 8px radius, 16px glyphs in 32px buttons.
    Item {
        id: toolbar

        visible: panelRoot.frozen
        z: 3
        anchors {
            horizontalCenter: panelRoot.horizontalCenter
            top: panelRoot.top
            topMargin: 16
        }
        implicitWidth: toolbarBg.implicitWidth
        implicitHeight: toolbarBg.implicitHeight

        // Comes down from the edge
        transform: Translate {
            id: toolbarShift
        }
        NumberAnimation {
            target: toolbarShift
            property: "y"
            running: panelRoot.frozen
            from: -72
            to: 0
            duration: 250
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [0.1, 0.9, 0.2, 1, 1, 1]
        }

        WRectangularShadow {
            target: toolbarBg
        }

        Rectangle {
            id: toolbarBg

            anchors.fill: parent
            implicitHeight: 48
            implicitWidth: toolbarRow.implicitWidth + 16
            radius: Looks.radius.large
            color: Looks.colors.bg0Base
            border {
                width: 1
                color: Looks.colors.bg2Border
            }

            RowLayout {
                id: toolbarRow

                anchors {
                    fill: parent
                    margins: 8
                }
                spacing: 4

                // Segmented Camera / Video mode toggle (36x32 buttons, 16px glyphs)
                Rectangle {
                    id: mediaTabsTrack

                    implicitWidth: 72
                    implicitHeight: 32
                    radius: Looks.radius.medium
                    color: Looks.colors.bgPanelFooter
                    border {
                        width: 1
                        color: ColorUtils.transparentize(Looks.colors.bg0Border, 0.7)
                    }

                    Rectangle {
                        id: mediaIndicator

                        x: panelRoot.mediaType * 36
                        y: 0
                        width: 36
                        height: 32
                        radius: Looks.radius.medium
                        color: Looks.colors.bg2Base
                        border {
                            width: 1
                            color: Looks.colors.bg0Border
                        }

                        Behavior on x {
                            NumberAnimation {
                                duration: 160
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
                            }
                        }

                        Rectangle {
                            anchors {
                                horizontalCenter: parent.horizontalCenter
                                bottom: parent.bottom
                                bottomMargin: 1
                            }
                            width: 14
                            height: 3
                            radius: 1.5
                            color: Looks.colors.accent
                        }
                    }

                    Row {
                        anchors.fill: parent

                        SnipTabButton {
                            id: cameraTabBtn

                            glyphIcon: "camera"
                            active: panelRoot.mediaType === 0
                            tooltipText: panelRoot.tr("Snip")
                            onClicked: panelRoot.mediaType = 0
                        }

                        SnipTabButton {
                            id: videoTabBtn

                            glyphIcon: "video"
                            active: panelRoot.mediaType === 1
                            tooltipText: panelRoot.tr("Record")
                            onClicked: {
                                panelRoot.mediaType = 1;
                                panelRoot.textMode = false;
                                panelRoot.textArea = Qt.rect(0, 0, 0, 0);
                                if (panelRoot.selectionMode === 3)
                                    panelRoot.selectionMode = 0;
                            }
                        }
                    }
                }

                WToolbarButton {
                    id: selectionTypeBtn

                    implicitWidth: selectionTypeBtnRow.implicitWidth + 20
                    implicitHeight: 32
                    leftPadding: 10
                    rightPadding: 10
                    enabled: !panelRoot.textMode
                    onClicked: selectionTypeMenu.visible = !selectionTypeMenu.visible

                    contentItem: Row {
                        id: selectionTypeBtnRow

                        spacing: 6

                        FluentIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            genuine: true
                            icon: ["snip-rectangle", "snip-window", "snip-full-screen", "snip-freeform"][panelRoot.selectionMode]
                            color: Looks.colors.fg
                            implicitSize: 16
                        }

                        FluentIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            genuine: true
                            icon: "chevron-down"
                            color: Looks.colors.fg
                            implicitSize: 10
                        }
                    }

                    WMenu {
                        id: selectionTypeMenu

                        downDirection: true
                        x: -selectionTypeMenu.margins
                        y: selectionTypeBtn.height + 4
                        color: Looks.colors.bg1Base
                        onClosed: panelRoot.forceActiveFocus()
                        delegate: WMenuItem {
                            genuineIcon: true
                        }

                        Action {
                            icon.name: "snip-rectangle"
                            text: panelRoot.tr("Rectangle")
                            checked: panelRoot.selectionMode === 0
                            onTriggered: panelRoot.selectionMode = 0
                        }

                        Action {
                            icon.name: "snip-window"
                            text: panelRoot.tr("Window")
                            checked: panelRoot.selectionMode === 1
                            onTriggered: panelRoot.selectionMode = 1
                        }

                        Action {
                            icon.name: "snip-full-screen"
                            text: panelRoot.tr("Full screen")
                            checked: panelRoot.selectionMode === 2
                            onTriggered: panelRoot.selectionMode = 2
                        }

                        Action {
                            enabled: panelRoot.mediaType === 0
                            icon.name: "snip-freeform"
                            text: panelRoot.tr("Freeform")
                            checked: panelRoot.selectionMode === 3
                            onTriggered: panelRoot.selectionMode = 3
                        }
                    }

                    WToolTip {
                        extraVisibleCondition: selectionTypeBtn.hovered && !selectionTypeMenu.visible
                        text: panelRoot.tr("Snipping mode")
                    }
                }

                SnipIconButton {
                    id: annotateBtn

                    visible: panelRoot.mediaType === 0
                    glyphIcon: "image-edit"
                    checked: panelRoot.annotate
                    tooltipText: panelRoot.tr("Quick markup (Ctrl+E)")
                    onClicked: panelRoot.annotate = !panelRoot.annotate
                }

                WToolbarButton {
                    id: startBtn

                    visible: panelRoot.mediaType === 1
                    enabled: panelRoot.recordReady
                    implicitWidth: startRow.implicitWidth + 24
                    implicitHeight: 32
                    onClicked: panelRoot.startRecording()

                    contentItem: Item {
                        Row {
                            id: startRow

                            anchors.centerIn: parent
                            spacing: 8

                            FluentIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                icon: "record-filled"
                                genuine: true
                                implicitSize: 16
                                color: startBtn.enabled ? Looks.colors.danger : startBtn.fgColor
                            }
                            WText {
                                anchors.verticalCenter: parent.verticalCenter
                                font.pixelSize: 14
                                color: startBtn.fgColor
                                text: panelRoot.tr("Start")
                            }
                        }
                    }

                    WToolTip {
                        extraVisibleCondition: startBtn.hovered
                        text: panelRoot.services?.capture?.useObs ? panelRoot.tr("Record with OBS") : panelRoot.tr("Start recording")
                    }
                }

                SnipIconButton {
                    visible: panelRoot.mediaType === 1 && !panelRoot.services?.capture?.useObs
                    glyphIcon: panelRoot.services?.capture?.mic ? "mic-on" : "mic-off"
                    tooltipText: panelRoot.services?.capture?.mic ? panelRoot.tr("Mute microphone") : panelRoot.tr("Record microphone")
                    onClicked: panelRoot.services.capture.set("mic", !panelRoot.services.capture.mic)
                }

                SnipIconButton {
                    visible: panelRoot.mediaType === 1 && !panelRoot.services?.capture?.useObs
                    glyphIcon: panelRoot.services?.capture?.sound ? "speaker" : "speaker-mute"
                    tooltipText: panelRoot.services?.capture?.sound ? panelRoot.tr("Mute system sound") : panelRoot.tr("Record system sound")
                    onClicked: panelRoot.services.capture.set("sound", !panelRoot.services.capture.sound)
                }

                WToolbarSeparator {}

                SnipIconButton {
                    id: textBtn

                    glyphIcon: "scan-text"
                    checked: panelRoot.textMode
                    tooltipText: panelRoot.tr("Text extractor")
                    onClicked: panelRoot.toggleTextMode()
                }

                SnipIconButton {
                    id: pickerBtn

                    glyphIcon: "eyedropper"
                    tooltipText: panelRoot.tr("Color picker")
                    onClicked: {
                        const cap = panelRoot.services?.capture;
                        if (cap && typeof cap.colorPicker === "function")
                            panelRoot.deferredActionRequested(() => cap.colorPicker());
                        else
                            panelRoot.closeRequested();
                    }
                }

                WToolbarSeparator {}

                SnipIconButton {
                    id: closeBtn

                    glyphIcon: "dismiss"
                    tooltipText: panelRoot.tr("Close (Esc)")
                    onClicked: panelRoot.closeRequested()
                }
            }
        }
    }

    component SnipTabButton: AbstractButton {
        id: sTab

        required property string glyphIcon
        required property bool active
        required property string tooltipText

        width: 36
        height: 32
        hoverEnabled: true

        background: Rectangle {
            radius: Looks.radius.medium
            color: sTab.active
                ? "transparent"
                : sTab.down
                    ? Looks.colors.bg2Active
                    : sTab.hovered
                        ? Looks.colors.bg2Hover
                        : "transparent"
        }

        contentItem: Item {
            FluentIcon {
                anchors.centerIn: parent
                icon: sTab.glyphIcon
                genuine: true
                implicitSize: 16
                color: Looks.colors.fg
            }
        }

        WToolTip {
            extraVisibleCondition: sTab.hovered
            text: sTab.tooltipText
        }
    }

    component SnipIconButton: WToolbarButton {
        id: sBtn

        required property string glyphIcon
        required property string tooltipText

        implicitWidth: 32
        implicitHeight: 32

        contentItem: Item {
            FluentIcon {
                anchors.centerIn: parent
                icon: sBtn.glyphIcon
                genuine: !closes
                // The cross is 12 px wide in Windows, with or without its font
                implicitSize: closes ? 19 : 16

                readonly property bool closes: sBtn.glyphIcon === "dismiss"
                color: sBtn.fgColor
            }
        }

        WToolTip {
            extraVisibleCondition: sBtn.hovered
            text: sBtn.tooltipText
        }
    }
}
