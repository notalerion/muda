// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph screenshot & record selection overlay: inspired by glyph-rice shot/Shot.qml,
// rewritten for muda services.capture, multi-monitor coordinates, and zero idle wakeups.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"

Item {
    id: panelRoot

    required property var services
    required property GlyphTheme theme
    property ShellScreen targetScreen: null

    signal closeRequested()
    signal deferredActionRequested(action: var)

    // 0 = Image (Snip), 1 = Video (Record)
    property int mediaType: 0
    // 0 = Region, 1 = Window, 2 = Screen
    property int selectionMode: 0
    property bool annotate: false
    property bool recordSound: false

    property bool dragging: false
    property real dragStartX: 0
    property real dragStartY: 0
    property real dragEndX: 0
    property real dragEndY: 0

    readonly property bool compact: panelRoot.width < 920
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

    function triggerCapture(x: int, y: int, w: int, h: int, isFullscreen: bool): void {
        if (w <= 0 || h <= 0)
            return;
        const cap = panelRoot.services?.capture;
        if (!cap) {
            panelRoot.closeRequested();
            return;
        }
        const gx = Math.round(panelRoot.screenX + x);
        const gy = Math.round(panelRoot.screenY + y);
        const gw = Math.round(w);
        const gh = Math.round(h);
        const edit = Boolean(panelRoot.annotate);
        const isVideo = panelRoot.mediaType === 1;
        const sound = Boolean(panelRoot.recordSound);

        panelRoot.deferredActionRequested(() => {
            if (!isVideo) {
                if (typeof cap.screenshotArea === "function")
                    cap.screenshotArea(gx, gy, gw, gh, edit);
                else if (typeof cap.screenshot === "function")
                    cap.screenshot(isFullscreen ? "screen" : "region");
            } else if (typeof cap.recordArea === "function") {
                cap.recordArea(gx, gy, gw, gh, sound);
            } else if (typeof cap.record === "function") {
                cap.record(!isFullscreen, sound);
            }
        });
    }

    focus: true
    Component.onCompleted: {
        panelRoot.forceActiveFocus();
        const cap = panelRoot.services?.capture;
        panelRoot.mediaType = cap?.startWithVideo ? 1 : 0;
        panelRoot.recordSound = Boolean(cap?.startWithSound || cap?.sound);
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            panelRoot.closeRequested();
            event.accepted = true;
        } else if (event.key === Qt.Key_Tab) {
            panelRoot.selectionMode = (panelRoot.selectionMode + 1) % 3;
            event.accepted = true;
        } else if (event.key === Qt.Key_E && (event.modifiers & Qt.ControlModifier)) {
            panelRoot.annotate = !panelRoot.annotate;
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (panelRoot.selectionMode === 2) {
                panelRoot.triggerCapture(0, 0, Math.round(panelRoot.width), Math.round(panelRoot.height), true);
                event.accepted = true;
            }
        }
    }

    // Frozen desktop snapshot while selecting
    Loader {
        anchors.fill: parent
        active: panelRoot.targetScreen !== null

        sourceComponent: ScreencopyView {
            captureSource: panelRoot.targetScreen
            live: false
        }
    }

    MouseArea {
        id: dragArea

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: panelRoot.selectionMode === 0 ? Qt.CrossCursor : Qt.PointingHandCursor

        onPressed: mouse => {
            if (mouse.button === Qt.RightButton) {
                panelRoot.closeRequested();
                return;
            }
            if (panelRoot.selectionMode === 0) {
                panelRoot.dragging = true;
                panelRoot.dragStartX = mouse.x;
                panelRoot.dragStartY = mouse.y;
                panelRoot.dragEndX = mouse.x;
                panelRoot.dragEndY = mouse.y;
            }
        }

        onPositionChanged: mouse => {
            if (panelRoot.dragging && panelRoot.selectionMode === 0) {
                panelRoot.dragEndX = Math.max(0, Math.min(panelRoot.width, mouse.x));
                panelRoot.dragEndY = Math.max(0, Math.min(panelRoot.height, mouse.y));
            }
        }

        onReleased: mouse => {
            if (mouse.button !== Qt.LeftButton)
                return;
            if (panelRoot.selectionMode === 2) {
                panelRoot.triggerCapture(0, 0, Math.round(panelRoot.width), Math.round(panelRoot.height), true);
                return;
            }
            if (panelRoot.selectionMode === 1) {
                if (panelRoot.selectionWidth > 0 && panelRoot.selectionHeight > 0)
                    panelRoot.triggerCapture(panelRoot.selectionX, panelRoot.selectionY, panelRoot.selectionWidth, panelRoot.selectionHeight, false);
                return;
            }
            if (panelRoot.dragging) {
                const rx = panelRoot.selectionX;
                const ry = panelRoot.selectionY;
                const rw = panelRoot.selectionWidth;
                const rh = panelRoot.selectionHeight;
                panelRoot.dragging = false;
                if (rw >= 4 && rh >= 4)
                    panelRoot.triggerCapture(rx, ry, rw, rh, false);
            }
        }
    }

    NothingSelectionCutout {
        z: 1
        anchors.fill: parent
        theme: panelRoot.theme
        regionX: panelRoot.selectionX
        regionY: panelRoot.selectionY
        regionWidth: panelRoot.selectionWidth
        regionHeight: panelRoot.selectionHeight
        showSizePill: panelRoot.selectionMode !== 2
        showCrosshairs: panelRoot.selectionMode === 0 && dragArea.containsMouse
        cursorX: dragArea.mouseX
        cursorY: dragArea.mouseY
    }

    // Bottom-center Glyph floating pill dock + monospace keybind hint strip
    Column {
        id: dockCluster

        z: 3
        anchors {
            horizontalCenter: panelRoot.horizontalCenter
            bottom: panelRoot.bottom
            bottomMargin: 24
        }
        spacing: 8

        Rectangle {
            id: pillBar

            anchors.horizontalCenter: parent.horizontalCenter
            implicitWidth: Math.min(panelRoot.width - 24, barRow.implicitWidth + 16)
            implicitHeight: 48
            radius: 24
            color: panelRoot.theme.s1
            border {
                width: 1
                color: panelRoot.theme.s3
            }

            MouseArea {
                anchors.fill: parent
                onPressed: event => event.accepted = true
                onReleased: event => event.accepted = true
                onClicked: event => event.accepted = true
            }

            Row {
                id: barRow

                anchors.centerIn: parent
                spacing: panelRoot.compact ? 4 : 6

                ModeChip {
                    label: panelRoot.tr("region")
                    selected: panelRoot.selectionMode === 0
                    onClicked: panelRoot.selectionMode = 0
                }

                ModeChip {
                    label: panelRoot.tr("window")
                    selected: panelRoot.selectionMode === 1
                    onClicked: panelRoot.selectionMode = 1
                }

                ModeChip {
                    label: panelRoot.tr("screen")
                    selected: panelRoot.selectionMode === 2
                    onClicked: panelRoot.selectionMode = 2
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: 18
                    color: panelRoot.theme.s3
                }

                // Record toggle chip with single Nothing red live indicator dot when active
                ModeChip {
                    label: panelRoot.tr("record")
                    selected: panelRoot.mediaType === 1
                    showLiveDot: panelRoot.mediaType === 1
                    onClicked: panelRoot.mediaType = (panelRoot.mediaType === 1 ? 0 : 1)
                }

                ModeChip {
                    visible: panelRoot.mediaType === 0
                    label: panelRoot.tr("markup")
                    selected: panelRoot.annotate
                    onClicked: panelRoot.annotate = !panelRoot.annotate
                }

                ModeChip {
                    visible: panelRoot.mediaType === 1
                    label: panelRoot.tr("audio")
                    selected: panelRoot.recordSound
                    onClicked: {
                        panelRoot.recordSound = !panelRoot.recordSound;
                        panelRoot.services?.capture?.set("sound", panelRoot.recordSound);
                    }
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: 18
                    color: panelRoot.theme.s3
                }

                ModeChip {
                    label: panelRoot.tr("pick")
                    selected: false
                    onClicked: {
                        const cap = panelRoot.services?.capture;
                        if (cap && typeof cap.colorPicker === "function")
                            panelRoot.deferredActionRequested(() => cap.colorPicker());
                        else
                            panelRoot.closeRequested();
                    }
                }

                // Close circle button
                Rectangle {
                    id: closeCircle

                    anchors.verticalCenter: parent.verticalCenter
                    width: 32
                    height: 32
                    radius: 16
                    color: closeMa.containsMouse ? panelRoot.theme.fg : panelRoot.theme.s2
                    border {
                        width: 1
                        color: closeMa.containsMouse ? panelRoot.theme.fg : panelRoot.theme.s3
                    }

                    Text {
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: "×"
                        color: closeMa.containsMouse ? panelRoot.theme.ink : panelRoot.theme.fg
                        font {
                            family: panelRoot.theme.fonts.mono
                            pixelSize: 15
                        }
                    }

                    MouseArea {
                        id: closeMa

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panelRoot.closeRequested()
                    }
                }
            }
        }

        // Compact uppercase monospace keybind hint strip
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            implicitWidth: Math.min(panelRoot.width - 24, hintRow.implicitWidth + 24)
            implicitHeight: 26
            radius: 13
            color: panelRoot.theme.fade(panelRoot.theme.s1, 0.90)
            border {
                width: 1
                color: panelRoot.theme.s3
            }

            Row {
                id: hintRow

                anchors.centerIn: parent
                spacing: panelRoot.compact ? 10 : 16

                GlyphLabel {
                    text: panelRoot.selectionMode === 0
                        ? panelRoot.tr("drag select")
                        : (panelRoot.selectionMode === 1 ? panelRoot.tr("click window") : panelRoot.tr("click capture"))
                    px: 9
                    color: panelRoot.theme.grey
                }

                GlyphLabel {
                    text: `tab ${panelRoot.tr("mode")}`
                    px: 9
                    color: panelRoot.theme.grey
                }

                GlyphLabel {
                    visible: !panelRoot.compact && panelRoot.mediaType === 0
                    text: `ctrl+e ${panelRoot.tr("markup")}`
                    px: 9
                    color: panelRoot.theme.grey
                }

                GlyphLabel {
                    text: `esc ${panelRoot.tr("cancel")}`
                    px: 9
                    color: panelRoot.theme.grey
                }
            }
        }
    }

    component ModeChip: Rectangle {
        id: chip

        required property string label
        property bool selected: false
        property bool showLiveDot: false
        signal clicked()

        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        implicitWidth: chipRow.implicitWidth + (panelRoot.compact ? 16 : 22)
        implicitHeight: 32
        radius: 16
        color: chip.selected
            ? panelRoot.theme.fg
            : (chipMa.containsMouse ? panelRoot.theme.s2 : "transparent")
        border {
            width: chip.selected || chipMa.containsMouse ? 1 : 0
            color: chip.selected ? panelRoot.theme.fg : panelRoot.theme.s3
        }

        Row {
            id: chipRow

            anchors.centerIn: parent
            spacing: 6

            Rectangle {
                visible: chip.showLiveDot
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                radius: 3
                color: panelRoot.theme.accent
            }

            GlyphLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.label
                px: panelRoot.compact ? 9 : 10
                color: chip.selected ? panelRoot.theme.ink : panelRoot.theme.fg
            }
        }

        MouseArea {
            id: chipMa

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }
}
