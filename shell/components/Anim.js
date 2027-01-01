// SPDX-License-Identifier: GPL-3.0-or-later
.pragma library

const plain = ["small", "normal", "large", "extraLarge"];
const expressive = ["expressiveFastSpatial", "expressiveDefaultSpatial", "expressiveSlowSpatial", "expressiveFastEffects", "expressiveDefaultEffects", "expressiveSlowEffects"];

const durations = [...plain, ...plain, ...expressive];
const curves = [...plain.map(() => "standard"), ...plain.map(() => "emphasized"), ...expressive];

function durationOf(type) {
    return durations[type] ?? "normal";
}

function curveOf(type) {
    return curves[type] ?? "standard";
}
