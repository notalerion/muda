// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/deck/Deck.qml, its two windows (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Caelestia.Components
import "../../../styles/nothing/glyph"

Scope {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool open: false
    property bool byPointer: false
    property bool alive: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-deck-nothing"
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen?.name ?? ""

    readonly property var known: ["clock", "weather", "perf", "net", "media"]
    readonly property var parts: (root.services?.taskbar?.get("deck") ?? root.known).filter(id => root.known.includes(id))
    readonly property bool fullscreen: Hyprland.monitorFor(root.screen)?.activeWorkspace?.hasFullscreen ?? false
    readonly property bool wantsPointer: root.committed && !root.open && !root.fullscreen && root.parts.length > 0
        && root.services?.taskbar?.get("deckHover") === true && root.services?.session?.locked !== true

    readonly property int barWidth: {
        const options = root.services?.taskbar;
        const thickness = { small: 52, large: 76 }[options?.get("height")] ?? 64;
        return ["left", "right"].includes(Theme.barAt) ? thickness + (options?.get("margin") ?? 14) : 0;
    }

    function close(): void {
        root.bus.close("deck", root.screenName);
    }

    onCommittedChanged: {
        if (!root.committed)
            root.open = root.alive = false;
    }

    Skin {
        tokens: root.tokens
        services: root.services
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "deck" || (screenName !== "" && screenName !== root.screenName))
                return;
            root.open = isOpen && root.parts.length > 0;
            if (root.open) {
                root.alive = true;
                root.services.weather.reload();
            } else {
                root.byPointer = false;
            }
        }
    }

    Connections {
        target: root.services?.session ?? null

        function onLockedChanged(): void {
            if (root.services.session.locked && root.open)
                root.close();
        }
    }

    LazyLoader {
        active: root.wantsPointer

        component: ExclusionZone {
            screen: root.screenName
            name: "muda-deck-edge"
            edge: Qt.BottomEdge
            zone: -1
            size: Qt.size(Math.round((root.screen?.width ?? 1920) * 0.6), 2)
            sensitive: true
            onHoveredChanged: hovered ? dwell.restart() : dwell.stop()

            property Timer dwell: Timer {
                interval: 150
                onTriggered: {
                    root.byPointer = true;
                    root.bus.open("deck", root.screenName);
                }
            }
        }
    }

    LazyLoader {
        active: root.committed && root.alive

        component: PanelWindow {
            id: win

            property real shown: 0
            readonly property real across: root.screen?.width ?? 1920
            readonly property real wide: Theme.scaleOf(root.screen)
            readonly property bool beside: root.barWidth > 0 && (win.across - deck.width * win.wide) / 2 < root.barWidth * win.wide + 12
            readonly property real taken: win.beside ? root.barWidth * win.wide : 0
            readonly property real fit: Math.min(win.wide, (win.across - win.taken - 24) / deck.width)
            readonly property int gap: Math.round((win.across - win.taken - deck.width * win.fit) / 2)

            Component.onCompleted: win.shown = Qt.binding(() => root.open ? 1 : 0)
            onShownChanged: {
                if (win.shown === 0 && !root.open)
                    root.alive = false;
            }

            Behavior on shown {
                NumberAnimation {
                    duration: Theme.t
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.glide
                }
            }

            screen: root.screen
            anchors {
                bottom: true
                left: win.beside && Theme.barAt === "left"
                right: win.beside && Theme.barAt === "right"
            }
            margins {
                left: win.beside ? win.taken + win.gap : 0
                right: win.beside ? win.taken + win.gap : 0
            }
            implicitWidth: Math.ceil(deck.width * win.fit)
            implicitHeight: Math.ceil((deck.height + 14) * win.fit)
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: root.surfaceNamespace
            WlrLayershell.keyboardFocus: root.open && !root.byPointer ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            HyprlandFocusGrab {
                windows: [win]
                active: root.open && !root.byPointer
                onCleared: {
                    if (root.open)
                        root.close();
                }
            }

            Timer {
                id: leave

                interval: 300
                onTriggered: {
                    if (root.open)
                        root.close();
                }
            }

            Item {
                width: parent.width / win.fit
                height: parent.height / win.fit
                scale: win.fit
                transformOrigin: Item.TopLeft
                focus: true
                Keys.onEscapePressed: root.close()
                Keys.onSpacePressed: root.services.media.playPause()
                Keys.onLeftPressed: root.services.media.previous()
                Keys.onRightPressed: root.services.media.next()

                HoverHandler {
                    onHoveredChanged: hovered ? leave.stop() : leave.restart()
                }

                Deck {
                    id: deck

                    y: (1 - win.shown) * (height + 14)
                    opacity: win.shown
                    parts: root.parts
                    services: root.services
                    open: root.open
                }
            }
        }
    }
}
