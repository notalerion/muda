// SPDX-License-Identifier: GPL-3.0-or-later
pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Scheme
import qs.modules.nexus
import qs.services

// Colours, letters and shapes of the style in use, for windows that are the same in every style but
// for their look (first start, games). Colours come from the settings kit of the style, its shapes from the key "look" of its profile.
Singleton {
    id: root

    // While the first start is open: plain grays and the shapes of Windows in every style, as no
    // style is chosen yet. Only the accent is the real one
    readonly property bool neutral: SettingsKit.services?.firstStart?.open ?? false
    readonly property var kit: root.neutral ? null : SettingsKit.kit
    readonly property var values: root.neutral ? ({ borders: true, shape: { row: 6, small: 4, button: 4, title: 28 } }) : SettingsKit.services?.profile?.look ?? ({})
    readonly property bool nothing: !root.own && root.values.dots === true
    readonly property bool windows: !root.own && root.values.borders === true
    readonly property bool dark: SettingsKit.kit?.dark ?? Colours.mode !== ColoursImpl.Light

    function plain(dark: string, light: string, other: color): color {
        return root.neutral ? (root.dark ? dark : light) : other;
    }

    function said(role: string): color {
        const [dark, light] = [].concat(root.values.colours?.[role] ?? "#808080");
        return root.dark ? dark : light ?? dark;
    }

    readonly property color bg: root.plain("#202020", "#f3f3f3", root.kit?.bg ?? Colours.palette.surface)
    readonly property color windowBg: SettingsKit.kit?.windowBg !== undefined && root.windows ? SettingsKit.kit.windowBg : root.bg
    readonly property color card: root.plain("#0dffffff", "#b3ffffff", root.kit?.cardColor ?? Colours.palette.surfaceContainer)
    readonly property color cardHover: root.plain("#17ffffff", "#ffffff", root.kit?.cardHover ?? Colours.palette.surfaceContainerHigh)
    readonly property color line: root.plain("#19000000", "#0f000000", root.kit?.cardBorderColor ?? "transparent")
    readonly property color fg: root.plain("#ffffff", "#1a1a1a", root.kit?.fg ?? Colours.palette.onSurface)
    readonly property color subfg: root.plain("#c5c5c5", "#5f5f5f", root.kit?.subfg ?? Colours.palette.onSurfaceVariant)
    readonly property color accent: root.neutral && SettingsKit.kit?.dotFont !== undefined ? root.fg : SettingsKit.kit?.accent ?? Colours.palette.primary
    readonly property color accentFg: root.neutral && SettingsKit.kit?.dotFont !== undefined ? root.bg : SettingsKit.kit?.accentFg ?? Colours.palette.onPrimary
    readonly property color field: root.plain("#0fffffff", "#b3ffffff", root.kit?.inputBg ?? Colours.palette.surfaceContainerHighest)
    readonly property color fieldLine: root.plain("#24ffffff", "#24000000", root.kit?.inputBorder ?? "transparent")
    readonly property color bad: root.kit?.danger ?? (root.windows ? (root.neutral ? root.plain("#ff99a4", "#c42b1c", "transparent") : root.said("bad")) : Colours.palette.error)
    // The main button: white on black in nothing
    readonly property color button: root.nothing ? root.fg : root.accent
    readonly property color buttonFg: root.nothing ? root.bg : root.accentFg

    // Any other button
    readonly property color quiet: root.own ? Colours.palette.secondaryContainer : root.windows ? root.field : "transparent"
    readonly property color quietFg: root.own ? Colours.palette.onSecondaryContainer : root.fg

    readonly property string font: (root.neutral && SettingsKit.kit?.dotFont !== undefined ? undefined : SettingsKit.kit?.fontFamily) ?? Tokens.font.body.medium.family
    readonly property string titleFont: root.nothing ? root.kit.dotFont ?? root.font : root.windows ? root.font : Tokens.font.title.large.family
    readonly property string smallFont: root.nothing ? root.kit.monoFont ?? root.font : root.font
    // Caelestia's own rows (ToggleRow) give their letters in points
    readonly property bool own: !root.neutral && !root.kit
    readonly property int text: root.own ? Math.round(Tokens.font.body.small.pointSize * 4 / 3) : 14
    readonly property int subText: root.own ? Math.round(Tokens.font.label.small.pointSize * 4 / 3) : 12
    readonly property int title: root.values.shape?.title ?? 32

    readonly property int radius: root.values.shape?.row ?? 20
    readonly property int small: root.values.shape?.small ?? 14
    readonly property int buttonRadius: Math.min(18, root.values.shape?.button ?? 18)
    readonly property int buttonHeight: root.windows ? 32 : 36
    readonly property int quick: root.time(root.nothing ? 120 : root.windows ? 167 : 200)

    function time(ms: real): int {
        return Math.round(ms * Saver.motion);
    }
}
