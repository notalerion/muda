// SPDX-License-Identifier: GPL-3.0-or-later
// The one place where greys take the hue of the accent, for every style and its settings kit.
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

// What acrylic does: the hue of what lies behind (a colour, null for none) at the brightness of the grey
function glass(grey, behind) {
    const c = Qt.color(grey);
    if (!behind)
        return c;
    const lum = v => 0.3 * v.r + 0.59 * v.g + 0.11 * v.b;
    const l = lum(c), d = l - lum(behind);
    const v = [behind.r + d, behind.g + d, behind.b + d];
    const top = Math.max(...v), low = Math.min(...v);
    const k = Math.min(1, top > 1 ? (1 - l) / (top - l) : 1, low < 0 ? l / (l - low) : 1);
    return Qt.rgba(l + (v[0] - l) * k, l + (v[1] - l) * k, l + (v[2] - l) * k, c.a);
}

// Black or white, whichever reads better on the colour (WCAG contrast, always above 4.5:1)
function textOn(colour) {
    const c = Qt.color(colour);
    const lin = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
    const l = 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
    return l > 0.179 ? "#000000" : "#ffffff";
}
