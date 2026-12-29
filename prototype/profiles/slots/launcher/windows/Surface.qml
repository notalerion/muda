// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/startMenu/WaffleStartMenu.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/windows"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool open: false
    property bool warmed: false
    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""

    readonly property bool barAtBottom: root.tokens?.bottom !== false
    readonly property bool leftAlignApps: root.services?.taskbar?.get("alignment") === "left" || Boolean(root.tokens?.leftAlignApps ?? false)
    readonly property int preferredWidth: Number(root.tokens?.width ?? 640)
    readonly property int preferredHeight: Number(root.tokens?.height ?? 620)
    readonly property int barOffset: Number(root.tokens?.offset ?? 12)
    readonly property int hostWidth: root.width > 0 ? root.width : (root.screen?.width ?? 1920)
    readonly property int hostHeight: root.height > 0 ? root.height : (root.screen?.height ?? 1080)

    // 0 below the taskbar, 1 open. WinUI: in 250 ms, slowing down; out 167 ms, speeding up
    property real rise: root.open ? 1 : 0

    Behavior on rise {
        enabled: root.committed

        NumberAnimation {
            duration: root.open ? 250 : 167
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.open ? [0, 0, 0, 1, 1, 1] : Looks.transition.easing.bezierCurve.easeOut
        }
    }

    signal prepareOpenRequested()
    signal focusSearchRequested()

    function syncStyle(): void {
        Looks.sync(root.tokens, root.services, root.bus);
    }

    Component.onCompleted: {
        root.syncStyle();
        if (root.bus && typeof root.bus.isOpen === "function" && root.bus.isOpen("launcher", root.screenName))
            root.open = true;
    }
    onTokensChanged: root.syncStyle()

    onOpenChanged: {
        if (root.open) {
            root.warmed = true;
            root.prepareOpenRequested();
        }
    }

    PanelLife {
        bus: root.bus
        slot: "launcher"
        screenName: root.screen ? root.screen.name : ""
        committed: root.committed
        built: root.warmed
        showing: root.visible
        services: root.services
        keep: true
        delay: 350
        onBuild: root.warmed = true
        onRelease: root.warmed = false
    }

    Connections {
        target: root.services?.profile ?? null

        function onModeChanged(): void {
            root.syncStyle();
        }
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "launcher")
                return;
            if (screenName !== "" && screenName !== root.screenName)
                return;
            root.open = isOpen;
            if (isOpen) {
                Qt.callLater(() => {
                    if (root.open)
                        root.focusSearchRequested();
                });
            }
        }

        function onEvent(topic: string, screenName: string, payload: var): void {
            if (topic !== "launcher.focusSearch")
                return;
            if (screenName !== "" && screenName !== root.screenName)
                return;
            if (root.open)
                Qt.callLater(() => {
                    if (root.open)
                        root.focusSearchRequested();
                });
        }
    }

    visible: root.committed && (root.open || root.rise > 0)
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "muda-proto-launcher-windows"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Normal // the taskbar stays usable while the menu is open
    WlrLayershell.keyboardFocus: root.visible && root.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Loader {
        id: menuLoader

        anchors.fill: parent
        active: root.committed && (root.warmed || root.open || root.rise > 0)
        asynchronous: !root.open && root.rise === 0
        visible: root.visible
        enabled: root.open

        sourceComponent: Item {
            anchors.fill: parent
            focus: root.open

            MouseArea {
                anchors.fill: parent
                onClicked: root.bus.close("launcher", root.screenName)
            }

            StartMenuContent {
                id: menuContent

                readonly property int clampedWidth: Math.max(260, Math.min(root.preferredWidth, root.hostWidth - 20))
                readonly property int clampedHeight: Math.max(260, Math.min(root.preferredHeight, root.hostHeight - root.barOffset - 16))

                width: menuContent.clampedWidth
                height: menuContent.clampedHeight
                x: root.leftAlignApps ? 12 : Math.round((root.hostWidth - menuContent.width) / 2)
                y: root.barAtBottom
                    ? Math.max(12, root.hostHeight - menuContent.height - root.barOffset)
                    : Math.min(root.barOffset, Math.max(12, root.hostHeight - menuContent.height - 12))

                services: root.services
                bus: root.bus
                screenName: root.screenName
                panelActive: root.visible

                // The window ends at the taskbar, so the menu comes up from behind it
                opacity: root.rise
                transform: Translate {
                    y: (1 - root.rise) * (root.barAtBottom ? 1 : -1) * (menuContent.height + root.barOffset)
                }

                Component.onCompleted: {
                    if (root.open) {
                        menuContent.resetForOpen();
                        Qt.callLater(() => {
                            if (root.open)
                                menuContent.focusSearch();
                        });
                    }
                }

                Connections {
                    target: root

                    function onPrepareOpenRequested(): void {
                        menuContent.resetForOpen();
                    }

                    function onFocusSearchRequested(): void {
                        menuContent.focusSearch();
                    }
                }

                // Swallow clicks inside the card so the backdrop MouseArea does not dismiss it.
                MouseArea {
                    z: -1
                    anchors.fill: parent
                }
            }
        }
    }
}
