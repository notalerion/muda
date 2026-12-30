// SPDX-License-Identifier: GPL-3.0-or-later
pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Scheme
import qs.modules.nexus

// Colours, letters and shapes of the style in use, for windows that are the same in every style but
// for their look (first start, games). The numbers of nothing and windows come from their settings kit.
Singleton {
    id: root

    readonly property var kit: SettingsKit.kit
    // "default", "nothing" or "windows"; a style of the user looks like the one it is made from
    readonly property string style: !root.kit ? "default" : root.kit.dotFont !== undefined ? "nothing" : "windows"
    readonly property bool nothing: root.style === "nothing"
    readonly property bool windows: root.style === "windows"
    readonly property bool dark: root.kit?.dark ?? !Colours.light

    readonly property color bg: root.kit?.bg ?? Colours.palette.surface
    readonly property color windowBg: root.kit?.windowBg ?? root.bg
    readonly property color card: root.kit?.cardColor ?? Colours.palette.surfaceContainer
    readonly property color cardHover: root.kit?.cardHover ?? Colours.palette.surfaceContainerHigh
    readonly property color line: root.kit?.cardBorderColor ?? "transparent"
    readonly property color fg: root.kit?.fg ?? Colours.palette.onSurface
    readonly property color subfg: root.kit?.subfg ?? Colours.palette.onSurfaceVariant
    readonly property color accent: root.kit?.accent ?? Colours.palette.primary
    readonly property color accentFg: root.kit?.accentFg ?? Colours.palette.onPrimary
    readonly property color field: root.kit?.inputBg ?? Colours.palette.surfaceContainerHighest
    readonly property color fieldLine: root.kit?.inputBorder ?? "transparent"
    readonly property color bad: root.kit?.danger ?? (root.windows ? (root.dark ? "#ff99a4" : "#c42b1c") : Colours.palette.error)
    // The main button: white on black in nothing
    readonly property color button: root.nothing ? root.fg : root.accent
    readonly property color buttonFg: root.nothing ? root.bg : root.accentFg

    readonly property string font: root.kit?.fontFamily ?? Tokens.font.body.medium.family
    readonly property string titleFont: root.nothing ? root.kit.dotFont : root.kit?.fontFamily ?? Tokens.font.title.large.family
    readonly property string smallFont: root.nothing ? root.kit.monoFont ?? root.font : root.font
    readonly property int text: 14
    readonly property int title: root.nothing ? 40 : root.windows ? 28 : 32

    readonly property int radius: root.nothing ? 16 : root.windows ? 6 : 20
    readonly property int small: root.nothing ? 12 : root.windows ? 4 : 14
    readonly property int buttonRadius: root.windows ? 4 : 18
    readonly property int buttonHeight: root.windows ? 32 : 36
    readonly property int quick: root.nothing ? 120 : root.windows ? 167 : 200
}
