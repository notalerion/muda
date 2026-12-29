// SPDX-License-Identifier: GPL-3.0-or-later
// The one place where greys take the hue of the accent, for Looks and the settings kits.
.pragma library

// grey: any colour; accent: a colour; amount: 0..100. Lightness and alpha stay, so text stays readable.
// An accent that is itself grey tints little or nothing.
function tinted(grey, accent, amount) {
    const c = Qt.color(grey);
    const a = Qt.color(accent);
    const k = Math.max(0, Math.min(100, Number(amount) || 0)) / 100;
    if (k === 0)
        return c;
    return Qt.hsla(Math.max(0, a.hslHue), k * Math.min(1, a.hslSaturation * 3), c.hslLightness, c.a);
}

// Black or white, whichever reads better on the colour (WCAG contrast, always above 4.5:1)
function textOn(colour) {
    const c = Qt.color(colour);
    const lin = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
    const l = 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
    return l > 0.179 ? "#000000" : "#ffffff";
}
