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

const SRGB_LUT = (() => {
    const lut = new Float64Array(256);
    for (let i = 0; i < 256; i++) {
        const v = i / 255;
        lut[i] = v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
    }
    return lut;
})();

function luminance(colour) {
    const c = Qt.color(colour);
    return 0.2126 * SRGB_LUT[(c.r * 255 + 0.5) | 0]
        + 0.7152 * SRGB_LUT[(c.g * 255 + 0.5) | 0]
        + 0.0722 * SRGB_LUT[(c.b * 255 + 0.5) | 0];
}

function textOn(colour) {
    return luminance(colour) > 0.179 ? "#000000" : "#ffffff";
}

function contrastLum(a, b) {
    return a > b ? (a + 0.05) / (b + 0.05) : (b + 0.05) / (a + 0.05);
}

function contrast(one, other) {
    return contrastLum(luminance(one), luminance(other));
}

function legible(colour, ground) {
    const c = Qt.color(colour);
    const gLum = luminance(ground);
    if (contrastLum(luminance(c), gLum) >= 4.5)
        return c;
    const hue = Math.max(0, c.hslHue), sat = c.hslSaturation;
    const up = gLum <= 0.179;
    let lo = up ? c.hslLightness : 0;
    let hi = up ? 1 : c.hslLightness;
    let best = Qt.hsla(hue, sat, up ? 1 : 0, 1);
    for (let step = 0; step < 8; step++) {
        const mid = (lo + hi) * 0.5;
        const probe = Qt.hsla(hue, sat, mid, 1);
        if (contrastLum(luminance(probe), gLum) >= 4.5) {
            best = probe;
            if (up)
                hi = mid;
            else
                lo = mid;
        } else if (up) {
            lo = mid;
        } else {
            hi = mid;
        }
    }
    return best;
}
