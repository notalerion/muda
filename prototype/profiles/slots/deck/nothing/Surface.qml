// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/deck/Deck.qml, its two windows (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Caelestia.Components
import qs.pieces
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

GlyphPanel {
    id: root

    property bool byPointer: false

    readonly property var known: ["clock", "weather", "perf", "net", "media"]
    readonly property var parts: (root.services?.taskbar?.get("deck") ?? root.known).filter(id => root.known.includes(id))
    readonly property bool fullscreen: Hyprland.monitorFor(root.screen)?.activeWorkspace?.hasFullscreen ?? false
    readonly property bool wantsPointer: root.committed && !root.open && !root.fullscreen && root.parts.length > 0
        && root.services?.taskbar?.get("deckHover") === true

    readonly property int barWidth: {
        const options = root.services?.taskbar;
        const thickness = { small: 52, large: 76 }[options?.get("height")] ?? 64;
        return ["left", "right"].includes(Theme.barAt) ? thickness + (options?.get("margin") ?? 14) : 0;
    }

    readonly property DeckView deck: root.picture as DeckView
    readonly property bool atLeft: root.deck?.beside === true && Theme.barAt === "left"
    readonly property bool atRight: root.deck?.beside === true && Theme.barAt === "right"
    readonly property real away: root.atLeft || root.atRight ? root.deck.away : 0

    slot: "deck"
    fresh: true
    passive: root.byPointer
    edges: ["bottom", ...(root.atLeft ? ["left"] : []), ...(root.atRight ? ["right"] : [])]
    hitArea: Qt.rect(root.atLeft ? root.away : 0, 0, Math.max(0, root.width - root.away), root.height)
    view: DeckView {}
    onOpenChanged: {
        if (!root.open)
            root.byPointer = false;
        else if (root.parts.length === 0)
            root.dismiss();
        else
            root.services.weather.reload();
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

    component DeckView: PanelView {
        id: view

        readonly property real across: root.screen?.width ?? 1920
        readonly property real wide: Theme.scaleOf(root.screen)
        readonly property bool beside: root.barWidth > 0 && (view.across - deck.width * view.wide) / 2 < root.barWidth * view.wide + 12
        readonly property real taken: view.beside ? root.barWidth * view.wide : 0
        readonly property real fit: Math.min(view.wide, (view.across - view.taken - 24) / deck.width)
        readonly property int away: view.beside ? view.taken + Math.round((view.across - view.taken - deck.width * view.fit) / 2) : 0

        motion: way
        implicitWidth: Math.ceil(deck.width * view.fit) + view.away
        implicitHeight: Math.ceil((deck.height + 14) * view.fit)

        Keys.onSpacePressed: root.services.media.playPause()
        Keys.onLeftPressed: root.services.media.previous()
        Keys.onRightPressed: root.services.media.next()

        PanelMotion {
            id: way

            enterTime: Theme.t
            exitTime: Theme.t
            enterCurve: Theme.glide
            exitCurve: Theme.glide
        }

        Timer {
            id: leave

            interval: 300
            onTriggered: root.dismiss()
        }

        Item {
            x: root.atLeft ? view.away : 0
            width: deck.width
            height: deck.height + 14
            scale: view.fit
            transformOrigin: Item.TopLeft

            HoverHandler {
                onHoveredChanged: hovered ? leave.stop() : leave.restart()
            }

            Deck {
                id: deck

                y: (1 - way.progress) * (height + 14)
                opacity: way.progress
                parts: root.parts
                services: root.services
                open: root.open
            }
        }
    }
}
