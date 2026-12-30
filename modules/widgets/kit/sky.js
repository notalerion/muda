// SPDX-License-Identifier: GPL-3.0-or-later
.pragma library

function kind(name) {
    return /thunder|storm/.test(name) ? "storm" : /snow/.test(name) ? "snow" : /rain|drizzle|shower/.test(name) ? "rain" : /fog|mist/.test(name) ? "fog"
        : /partly/.test(name) ? "partly" : /clear|sunny/.test(name) ? "clear" : /^cloud(y)?$/.test(name) ? "cloudy" : "none";
}

// From: upstream/glyph-rice/config/quickshell/glyph/services/Weather.qml
function sign(name, night) {
    return ({
        clear: night ? "\u{F0594}" : "\u{F0599}", partly: "\u{F0595}", cloudy: "\u{F0590}", fog: "\u{F0591}",
        storm: "\u{F0593}", snow: "\u{F0598}", rain: "\u{F0597}", none: "\u{F0164}"
    })[kind(name)];
}

function bare(degrees) {
    return String(degrees).replace(/\s*[CF]$/, "");
}
