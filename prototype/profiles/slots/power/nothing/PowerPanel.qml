// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph power overlay: visual design adapted from glyph-rice power/Power.qml (GPL-3.0),
// rewritten for per-screen responsive geometry, muda services.session, and zero idle wakeups.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    // Set by Surface.qml
    property bool open: false
    property int selectedIndex: 0
    property bool uptimeSubscribed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0

    readonly property var actions: [
        { label: root.tr("LOCK"), method: "lock" },
        ...(root.services?.session?.canSuspend === false ? [] : [{ label: root.tr("SLEEP"), method: "suspend" }]),
        { label: root.tr("SHUT DOWN"), method: "poweroff" },
        { label: root.tr("REBOOT"), method: "reboot" },
        { label: root.tr("LOG OUT"), method: "logout" },
        ...(root.services?.session?.canSwitchUser ? [{ label: root.tr("SWITCH USER"), method: "switchUser" }] : []),
        { label: root.tr("TASK MANAGER"), method: "taskManager" }
    ]

    readonly property bool portrait: root.width < root.height || root.width < 880
    readonly property real uiScale: Math.max(
        0.42,
        Math.min(
            1.0,
            Math.min(
                root.width / (root.portrait ? 780 : 1720),
                root.height / (root.portrait ? 1280 : 980)
            )
        )
    )

    readonly property int openWindowCount: {
        const list = root.services?.wm?.toplevels;
        return (list !== null && list !== undefined && typeof list.length === "number") ? list.length : 0;
    }

    readonly property var uptimeStats: root.parseUptime(String(root.services?.system?.uptime ?? ""))

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    function screenKey(): string {
        return root.screen ? root.screen.name : "";
    }

    readonly property bool isFocusedScreen: {
        const fm = String(root.services?.wm?.focusedMonitor ?? "");
        if (fm === "" && root.services?.displays?.main)
            return root.screenKey() === root.services.displays.main;
        return fm === "" || fm === root.screenKey();
    }

    function closePanel(): void {
        const key = root.screenKey();
        if (root.bus && typeof root.bus.isOpen === "function" && root.bus.isOpen("power", ""))
            root.bus.close("power", "");
        if (root.bus && (key === "" || typeof root.bus.isOpen !== "function" || root.bus.isOpen("power", key)))
            root.bus.close("power", key);
    }

    function syncUptimeSubscription(wantActive: bool): void {
        if (wantActive === root.uptimeSubscribed)
            return;
        root.uptimeSubscribed = wantActive;
        if (root.services?.system && typeof root.services.system.setUptimeActive === "function")
            root.services.system.setUptimeActive(wantActive);
    }

    function triggerSelected(): void {
        const idx = Math.max(0, Math.min(root.actions.length - 1, root.selectedIndex));
        const methodName = root.actions[idx].method;
        root.closePanel();
        const sess = root.services?.session;
        if (methodName === "taskManager")
            sess?.execApp("taskManager");
        else if (sess && typeof sess[methodName] === "function")
            sess[methodName]();
    }

    function parseUptime(raw: string): var {
        const s = raw.trim();
        if (s === "")
            return { display: "0:00", fraction: 0.0 };

        let totalMinutes = 0;
        const colon = /^(\d+):(\d{1,2})/.exec(s);
        if (colon) {
            totalMinutes = parseInt(colon[1], 10) * 60 + parseInt(colon[2], 10);
        } else if (/^\d+$/.test(s)) {
            totalMinutes = Math.floor(parseInt(s, 10) / 60);
        } else {
            const dMatch = /(\d+)\s*d/i.exec(s);
            const hMatch = /(\d+)\s*h/i.exec(s);
            const mMatch = /(\d+)\s*m/i.exec(s);
            if (dMatch || hMatch || mMatch) {
                totalMinutes = (dMatch ? parseInt(dMatch[1], 10) * 1440 : 0)
                    + (hMatch ? parseInt(hMatch[1], 10) * 60 : 0)
                    + (mMatch ? parseInt(mMatch[1], 10) : 0);
            }
        }

        const hours = Math.floor(totalMinutes / 60);
        const mins = totalMinutes % 60;
        const mm = mins < 10 ? ("0" + mins) : String(mins);
        // One full revolution of the 60-dot shift dial represents 6 hours (360 minutes), clamped cleanly to [0, 1].
        return {
            display: `${hours}:${mm}`,
            fraction: Math.max(0, Math.min(1, totalMinutes / 360))
        };
    }

    visible: root.committed && (root.open || motion.running)
    onOpenChanged: root.move()
    onCommittedChanged: root.move()
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "muda-proto-power-nothing"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: !root.visible
        ? WlrKeyboardFocus.None
        : (root.isFocusedScreen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)

    Component.onCompleted: {
        root.move();
        root.syncUptimeSubscription(root.visible);
    }

    onVisibleChanged: {
        root.syncUptimeSubscription(root.visible);
        if (root.visible) {
            root.selectedIndex = 0;
            keyScope.forceActiveFocus();
        }
    }

    Component.onDestruction: root.syncUptimeSubscription(false)

    GlyphPalette {
        id: pal

        tokens: root.tokens
        services: root.services
    }

    // Short and straight, see styles/nothing/Motion
    PanelMotion {
        id: motion
    }

    function move(): void {
        Motion.services = root.services;
        if (root.open && root.committed)
            motion.open();
        else
            motion.close();
    }

    FocusScope {
        id: keyScope

        opacity: motion.fade
        enabled: root.open

        anchors.fill: parent
        focus: root.visible

        Keys.onPressed: event => {
            const count = root.actions.length;
            if (event.key === Qt.Key_Up || event.key === Qt.Key_K || event.key === Qt.Key_Backtab) {
                root.selectedIndex = (root.selectedIndex + count - 1) % count;
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_J || event.key === Qt.Key_Tab) {
                root.selectedIndex = (root.selectedIndex + 1) % count;
            } else if (event.key === Qt.Key_Home) {
                root.selectedIndex = 0;
            } else if (event.key === Qt.Key_End) {
                root.selectedIndex = count - 1;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                root.triggerSelected();
            } else if (event.key === Qt.Key_Escape) {
                root.closePanel();
            } else {
                return;
            }
            event.accepted = true;
        }

        // Near-opaque backdrop scrim so underlying bars do not bleed through; clicking outside dismisses.
        Rectangle {
            anchors.fill: parent
            color: pal.fade(pal.bg, pal.light ? 0.98 : 0.99)

            MouseArea {
                anchors.fill: parent
                onClicked: root.closePanel()
            }
        }

        // Main responsive content area: side-by-side on landscape, stacked on portrait/compact screens.
        Item {
            id: stageArea

            anchors {
                fill: parent
                leftMargin: Math.round(Math.max(24, root.width * (root.portrait ? 0.08 : 0.11)))
                rightMargin: Math.round(Math.max(24, root.width * (root.portrait ? 0.08 : 0.10)))
                topMargin: Math.round(Math.max(24, root.height * 0.07))
                bottomMargin: Math.round(Math.max(56, root.height * 0.11))
            }

            // Left (or top in portrait): Doto scale action column with single red active dot.
            Column {
                id: actionColumn

                readonly property int baseWordPx: Math.max(44, Math.round(138 * root.uiScale))
                readonly property int activeRowH: Math.max(42, Math.round(baseWordPx * 0.88))
                readonly property int idleRowH: Math.max(22, Math.round(baseWordPx * 0.40))
                readonly property real idleScale: 0.42

                x: 0
                y: root.portrait ? 0 : Math.max(0, Math.round((stageArea.height - height) / 2))
                width: root.portrait ? stageArea.width : Math.max(200, stageArea.width - uptimeDial.width - Math.round(48 * root.uiScale))
                spacing: Math.max(10, Math.round(22 * root.uiScale))

                Repeater {
                    model: root.actions

                    Item {
                        id: actionRow

                        required property var modelData
                        required property int index

                        readonly property bool selected: root.selectedIndex === actionRow.index
                        readonly property int dotDiameter: Math.max(10, Math.round(24 * root.uiScale))
                        readonly property int rowGap: Math.max(10, Math.round(24 * root.uiScale))

                        width: Math.min(
                            actionColumn.width,
                            (actionRow.selected ? (dotDiameter + rowGap) : 0)
                                + Math.ceil(wordText.implicitWidth * (actionRow.selected ? 1.0 : actionColumn.idleScale))
                        )
                        height: actionRow.selected ? actionColumn.activeRowH : actionColumn.idleRowH

                        Behavior on height {
                            enabled: root.visible

                            NumberAnimation {
                                duration: pal.glideMs
                                easing.type: Easing.OutQuart
                            }
                        }

                        Rectangle {
                            id: redDot

                            anchors {
                                left: parent.left
                                verticalCenter: parent.verticalCenter
                            }
                            visible: actionRow.selected
                            width: actionRow.dotDiameter
                            height: actionRow.dotDiameter
                            radius: actionRow.dotDiameter / 2
                            color: pal.accent
                        }

                        GlyphNum {
                            id: wordText

                            x: actionRow.selected ? (actionRow.dotDiameter + actionRow.rowGap) : 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: actionRow.modelData.label
                            px: actionColumn.baseWordPx
                            transformOrigin: Item.Left
                            scale: actionRow.selected ? 1.0 : actionColumn.idleScale
                            color: actionRow.selected ? pal.fg : pal.mute

                            Behavior on scale {
                                enabled: root.visible

                                NumberAnimation {
                                    duration: pal.glideMs
                                    easing.type: Easing.OutQuart
                                }
                            }

                            Behavior on color {
                                enabled: root.visible

                                ColorAnimation {
                                    duration: pal.glideMs
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.selectedIndex = actionRow.index
                            onClicked: {
                                root.selectedIndex = actionRow.index;
                                root.triggerSelected();
                            }
                        }
                    }
                }
            }

            // Right (or bottom in portrait): 60-dot LED uptime dial with open window count.
            Item {
                id: uptimeDial

                readonly property int maxDial: root.portrait
                    ? Math.min(stageArea.width * 0.62, Math.max(150, stageArea.height - actionColumn.height - 32))
                    : Math.min(stageArea.width * 0.36, stageArea.height * 0.68)
                readonly property int dialSize: Math.max(140, Math.min(Math.round(420 * root.uiScale), Math.floor(maxDial)))

                x: root.portrait
                    ? Math.round((stageArea.width - dialSize) / 2)
                    : Math.max(0, stageArea.width - dialSize)
                y: root.portrait
                    ? Math.max(actionColumn.height + 24, stageArea.height - dialSize)
                    : Math.round((stageArea.height - dialSize) / 2)
                width: dialSize
                height: dialSize

                MouseArea {
                    anchors.fill: parent
                }

                GlyphRing {
                    anchors.fill: parent
                    count: 60
                    dotSize: Math.max(4, Math.round(uptimeDial.dialSize * 0.022))
                    value: root.uptimeStats.fraction
                    onColor: pal.fg
                    offColor: pal.s3
                }

                Column {
                    anchors.centerIn: parent
                    spacing: Math.max(6, Math.round(uptimeDial.dialSize * 0.035))

                    GlyphLabel {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.tr("uptime")
                        px: Math.max(9, Math.round(12 * root.uiScale))
                        color: pal.grey
                    }

                    GlyphNum {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.uptimeStats.display
                        px: Math.max(28, Math.round(uptimeDial.dialSize * 0.23))
                        color: pal.fg
                    }

                    GlyphLabel {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.openWindowCount === 1
                            ? root.tr("1 window open")
                            : `${root.openWindowCount} ${root.tr("windows open")}`
                        px: Math.max(9, Math.round(11 * root.uiScale))
                        color: pal.grey
                    }
                }
            }
        }

        // Bottom keybind legend
        Row {
            anchors {
                left: stageArea.left
                bottom: parent.bottom
                bottomMargin: Math.max(16, Math.round(36 * root.uiScale))
            }
            spacing: Math.max(14, Math.round(28 * root.uiScale))

            GlyphLabel {
                text: `↑↓ ${root.tr("select")}`
                px: Math.max(root.portrait ? 13 : 11, Math.round((root.portrait ? 15 : 12) * root.uiScale))
                color: pal.grey
            }

            GlyphLabel {
                text: `↵ ${root.tr("confirm")}`
                px: Math.max(root.portrait ? 13 : 11, Math.round((root.portrait ? 15 : 12) * root.uiScale))
                color: pal.grey
            }

            GlyphLabel {
                text: `esc ${root.tr("cancel")}`
                px: Math.max(root.portrait ? 13 : 11, Math.round((root.portrait ? 15 : 12) * root.uiScale))
                color: pal.grey
            }
        }
    }
}
