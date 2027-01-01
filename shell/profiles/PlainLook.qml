// SPDX-License-Identifier: GPL-3.0-or-later
// What a part hears of colours and letters while no style is worn: those of Caelestia, and where the parts lie
// From: DesktopHost.qml, SmallTools.qml and CaptureHost.qml, which had it each for itself
pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Scheme

Singleton {
    readonly property string parts: `file://${Quickshell.env("MUDA_PROFILES_ROOT") || Quickshell.shellPath("../prototype/profiles")}/slots`
    readonly property var tokens: {
        const c = Colours.palette;
        return {
            plain: true,
            fontFamily: Tokens.font.body.small.family,
            mode: Colours.mode === ColoursImpl.Light ? "light" : "dark",
            bg: String(c.surface),
            surface: String(c.surfaceContainer),
            raised: String(c.surfaceContainerHigh),
            fg: String(c.onSurface),
            muted: String(c.onSurfaceVariant),
            accent: String(c.primary),
            border: String(c.surfaceContainerHighest)
        };
    }
}
