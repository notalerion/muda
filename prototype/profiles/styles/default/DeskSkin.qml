// SPDX-License-Identifier: GPL-3.0-or-later
// The icons of the desktop and questions in the colours of Caelestia
import qs.pieces.desktop

DesktopSkin {
    id: skin

    property var tokens: null

    font: skin.tokens?.fontFamily ?? "Rubik"
    accent: skin.tokens?.accent ?? "#8aadf4"
    fg: skin.tokens?.fg ?? "#cad3f5"
    soft: skin.tokens?.muted ?? "#6e738d"
    pane: skin.tokens?.surface ?? "#24273a"
    border: skin.tokens?.border ?? "#363a4f"
}
