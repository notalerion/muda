// SPDX-License-Identifier: GPL-3.0-or-later
// Everything stands out more: nothing see-through, text and lines at full strength, a thick frame round what has the keys.
// It lies over the colours of the user and changes none of them. The kept file is read by hypr/hyprland/decoration.lua and
// modules/twins/kit/Look.qml too.
// New: looked at the contrast themes of Windows (four fixed palettes) and at high-contrast of GNOME (GTK programs only)
pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Scheme
import qs.pieces
import qs.utils

Singleton {
    id: root

    readonly property bool on: kept.values.on
    readonly property var ramps: Tint.highContrast

    function setOn(on: bool): void {
        kept.change({ on });
    }

    // Over the tokens of a style; empty while it is off
    function tokensFor(mode: string, accent: var, glass: var): var {
        if (!root.on)
            return {};
        const ramp = root.ramps[mode === "light" ? "light" : "dark"];
        return Object.assign({
            contrast: true,
            transparency: false,
            tint: 0,
            accentBars: false,
            accentFrames: false,
            glass: Object.assign({}, glass, { blur: false, border: true })
        }, ramp, accent ? { accent: String(Tint.legible(accent, ramp.bg)) } : {});
    }

    onOnChanged: {
        if (typeof Colours.contrast === "boolean")
            Colours.contrast = root.on;
        Hypr.extras.message(`eval require("hyprland.decoration").set_contrast(${root.on})`);
    }

    Kept {
        id: kept

        name: "high-contrast"
        standards: ({ on: false })
    }

    Component.onCompleted: {
        if (!kept.settled)
            kept.waitForJob();
    }
}
