// SPDX-License-Identifier: GPL-3.0-or-later
// The one place where greys take the hue of the accent, for every style and its settings kit.
.pragma library

// The greys of high contrast by the names of the tokens. The line reads 4.5:1 against the ground and against the text
var highContrast = {
    dark: { bg: "#000000", surface: "#000000", raised: "#262626", border: "#767676", quiet: "#a6a6a6", muted: "#e6e6e6", fg: "#ffffff" },
    light: { bg: "#ffffff", surface: "#ffffff", raised: "#e6e6e6", border: "#767676", quiet: "#595959", muted: "#262626", fg: "#000000" }
};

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

function luminance(colour) {
    const c = Qt.color(colour);
    const lin = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
    return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
}

// Black or white, whichever reads better on the colour (WCAG contrast, always above 4.5:1)
function textOn(colour) {
    return luminance(colour) > 0.179 ? "#000000" : "#ffffff";
}

function contrast(one, other) {
    const [low, high] = [luminance(one), luminance(other)].sort((a, b) => a - b);
    return (high + 0.05) / (low + 0.05);
}

function legible(colour, ground) {
    const c = Qt.color(colour);
    const step = textOn(ground) === "#ffffff" ? 0.02 : -0.02;
    let out = c;
    for (let l = c.hslLightness; contrast(out, ground) < 4.5 && l > 0 && l < 1; l += step)
        out = Qt.hsla(Math.max(0, c.hslHue), c.hslSaturation, Math.max(0, Math.min(1, l + step)), 1);
    return out;
}
