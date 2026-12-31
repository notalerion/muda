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

    readonly property bool barAtBottom: root.services?.taskbar?.get("place") !== "top" && root.tokens?.bottom !== false
    readonly property bool leftAlignApps: root.services?.taskbar?.get("alignment") === "left" || Boolean(root.tokens?.leftAlignApps ?? false)
    readonly property int preferredWidth: Number(root.tokens?.width ?? 640)
    readonly property int preferredHeight: Number(root.tokens?.height ?? 620)
    readonly property int barOffset: Number(root.tokens?.offset ?? 12)
    readonly property int hostWidth: root.width > 0 ? root.width : (root.screen?.width ?? 1920)
    readonly property int hostHeight: root.height > 0 ? root.height : (root.screen?.height ?? 1080)

    readonly property int phoneWidth: 280
    readonly property bool phoneBeside: Boolean(root.services?.near) && root.services.near.beside
    readonly property int clampedMenuWidth: Math.max(260, Math.min(root.preferredWidth, root.hostWidth - 20))
    readonly property int clampedMenuHeight: Math.max(260, Math.min(root.preferredHeight, root.hostHeight - root.barOffset - 16))
    readonly property bool phoneWanted: root.phoneBeside && root.clampedMenuWidth + root.phoneWidth + 32 <= root.hostWidth

    // 0 below the taskbar, 1 open
    readonly property real rise: motion.progress

    signal prepareOpenRequested()
    signal resetClosedRequested()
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
            if (motion.progress === 0)
                root.prepareOpenRequested();
            motion.open();
        } else {
            motion.close();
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
        content: menuLoader.item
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

    visible: root.committed && (root.open || motion.running)
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    mask: Region {
        width: root.open ? root.width : 0
        height: root.open ? root.height : 0
    }
    WlrLayershell.namespace: "muda-proto-launcher-windows"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Normal // the taskbar stays usable while the menu is open
    WlrLayershell.keyboardFocus: root.visible && root.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    PanelMotion {
        id: motion

        solid: true
        onClosed: {
            if (!root.open)
                root.resetClosedRequested();
        }
    }

    Backdrop {
        screen: root.screen
        bus: root.bus
        slot: "launcher"
        wholeScreen: true
        open: root.committed && root.open
        onPressed: root.bus.close("launcher", root.screenName)
    }

    Loader {
        id: menuLoader

        anchors.fill: parent
        active: root.committed && (root.warmed || root.open || motion.running)
        asynchronous: !root.open && !motion.running
        visible: root.visible
        enabled: root.open

        sourceComponent: Item {
            anchors.fill: parent
            focus: root.open

            MouseArea {
                anchors.fill: parent
                onClicked: root.bus.close("launcher", root.screenName)
            }

            // The phone beside the menu, both in the middle together; only built when switched on in Settings
            Loader {
                active: root.phoneWanted
                visible: active
                width: root.phoneWidth
                height: menuContent.height
                x: menuContent.x + menuContent.width + 8
                y: menuContent.y

                sourceComponent: StartPhone {
                    shown: root.phoneWanted && root.open
                    services: root.services
                    opacity: motion.fade
                    transform: Translate {
                        y: (1 - root.rise) * (root.barAtBottom ? 1 : -1) * (menuContent.height + root.barOffset)
                    }
                    onLeave: root.bus.close("launcher", root.screenName)
                }
            }

            StartMenuContent {
                id: menuContent

                width: root.clampedMenuWidth
                height: root.clampedMenuHeight
                x: root.leftAlignApps ? 12 : Math.round((root.hostWidth - menuContent.width - (root.phoneWanted ? root.phoneWidth + 8 : 0)) / 2)
                y: root.barAtBottom
                    ? Math.max(12, root.hostHeight - menuContent.height - root.barOffset)
                    : Math.min(root.barOffset, Math.max(12, root.hostHeight - menuContent.height - 12))

                services: root.services
                bus: root.bus
                screenName: root.screenName
                panelActive: root.visible

                // The window ends at the taskbar, so the menu comes up from behind it
                opacity: motion.fade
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

                    function onResetClosedRequested(): void {
                        menuContent.resetForClose();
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
