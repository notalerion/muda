// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/Theme.qml
// Colours, letters, sizes and times of glyph-rice by their names there, filled from our services through Skin
pragma Singleton

import QtQuick
import Quickshell
import qs.pieces
import ".."

Singleton {
    id: root

    property var tokens: ({})
    property var services: null

    readonly property GlyphTheme own: GlyphTheme {
        tokens: root.tokens
        services: root.services
    }
    readonly property bool light: root.own.light
    readonly property color bg: root.own.bg
    readonly property color s1: root.own.s1
    readonly property color s2: root.own.s2
    readonly property color s3: root.own.s3
    readonly property color mute: root.own.mute
    readonly property color grey: root.own.grey
    readonly property color fg: root.own.fg
    readonly property color ink: root.own.ink
    readonly property color accent: root.own.accent
    readonly property color red: root.own.danger
    readonly property color glow: root.light ? Qt.rgba(0, 0, 0, 0.3) : Qt.rgba(1, 1, 1, 0.6)
    readonly property bool contrast: root.tokens?.contrast === true
    readonly property color scrim: root.contrast ? root.bg : root.fade(root.bg, root.light ? 0.8 : 0.74)

    // Caelestia's own look: its letters, corners and signs in the panels that a key opens
    readonly property bool plain: root.tokens?.plain === true
    readonly property string words: root.plain ? root.tokens.fontFamily : root.mono
    readonly property string dot: GlyphFontStore.dot
    readonly property string ui: GlyphFontStore.ui
    readonly property string mono: GlyphFontStore.mono
    readonly property string nf: GlyphFontStore.icons

    function scaleOf(screen: var): real {
        return screen ? Math.min(Math.max(screen.width, screen.height) / 1920, Math.min(screen.width, screen.height) / 1080) : 1;
    }
    // The whole drawing grows with "Text size" of the settings, so no letter gets too large for its box
    function largerOn(screen: var): real {
        return root.scaleOf(screen) * (root.services?.access?.shellText ?? 1);
    }
    readonly property real s: root.scaleOf(Quickshell.screens[0])

    readonly property list<real> glide: [0.25, 1, 0.5, 1, 1, 1]
    readonly property bool moving: !Motion.off
    readonly property int t: Motion.time(350)

    function time(ms: real): int {
        return Motion.time(ms);
    }

    function fading(ms: real): int {
        return Motion.fading(ms);
    }

    readonly property list<string> looks: ["dots", "mono", "color", "vivid"]
    readonly property QtObject state: QtObject {
        readonly property bool light: root.light
        readonly property bool clock24: root.services?.clock?.twelve !== true
        readonly property bool dnd: root.services?.notifications?.dnd === true
        readonly property int corners: 100
        readonly property string barAt: root.barAt
        readonly property int wallLook: Math.max(0, root.looks.indexOf(root.services?.taskbar?.get("wallLook") ?? "color"))
        readonly property int wallPitch: root.services?.taskbar?.get("wallPitch") ?? 10
        readonly property int wallBright: root.services?.taskbar?.get("wallBright") ?? 100
    }
    readonly property string barAt: root.services?.taskbar?.get("barAt") ?? "left"
    readonly property bool barDocked: root.services?.taskbar?.get("shape") === "full"
    readonly property int barMargin: root.barDocked ? 0 : root.services?.taskbar?.get("margin") ?? 14

    // usual: what the profile file says for the size in the middle
    function barThickness(usual: var): int {
        return ({ small: 52, large: 76 })[root.services?.taskbar?.get("height")] ?? Number(usual ?? 64);
    }
    function barOn(screenName: string): bool {
        return root.services?.taskbar?.showsOn(screenName) ?? true;
    }

    function fade(c: color, a: real): color {
        return Qt.rgba(c.r, c.g, c.b, a);
    }
    function corner(px: real): real {
        return px * root.state.corners / 100;
    }
    function surf(part: string): color {
        return root.s1;
    }
    function tile(part: string): color {
        return root.s2;
    }
    function rim(part: string): color {
        return root.contrast ? root.s3 : root.s2;
    }
    function on(c: color): color {
        return Tint.textOn(c);
    }
    function hh(d: date): string {
        return root.services?.clock?.hour(d) ?? "";
    }
    function url(p: string): string {
        return p.startsWith("/") ? "file://" + p.split("/").map(encodeURIComponent).join("/") : p;
    }

    onServicesChanged: {
        if (root.services)
            Motion.services = root.services;
    }
}
