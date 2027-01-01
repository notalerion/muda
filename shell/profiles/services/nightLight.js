.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at hyprsunset's profiles (jump, no sunset) and gammastep (its own program, wants the place itself); the sun after https://gml.noaa.gov/grad/solcalc/solareqns.PDF

var NEUTRAL = 6500;
var WARMEST = 1500;
var FADE = 5 * 60000;
var STEP = 3000;
var DAY = 86400000;

function kelvin(strength, level) {
    return Math.round(NEUTRAL - (NEUTRAL - WARMEST) * strength / 100 * level);
}

function placeOf(text) {
    const parts = String(text ?? "").split(",").map(parseFloat);
    return parts.length === 2 && Math.abs(parts[0]) <= 90 && Math.abs(parts[1]) <= 180 ? parts.map(Math.round) : null;
}

function sun(day, place) {
    const rad = Math.PI / 180;
    const midnight = Date.UTC(day.getFullYear(), day.getMonth(), day.getDate());
    const year = 2 * Math.PI * (midnight - Date.UTC(day.getFullYear(), 0, 1)) / DAY / 365;
    const ahead = 229.18 * (0.000075 + 0.001868 * Math.cos(year) - 0.032077 * Math.sin(year) - 0.014615 * Math.cos(2 * year) - 0.040849 * Math.sin(2 * year));
    const tilt = 0.006918 - 0.399912 * Math.cos(year) + 0.070257 * Math.sin(year) - 0.006758 * Math.cos(2 * year) + 0.000907 * Math.sin(2 * year) - 0.002697 * Math.cos(3 * year) + 0.00148 * Math.sin(3 * year);
    const lat = place[0] * rad;
    const height = (Math.cos(90.833 * rad) - Math.sin(lat) * Math.sin(tilt)) / (Math.cos(lat) * Math.cos(tilt));
    const neverFullDayOrNight = Math.max(-0.9999, Math.min(0.9999, height));
    const half = Math.acos(neverFullDayOrNight) / rad * 4;
    const noon = 720 - 4 * place[1] - ahead;
    return { rises: midnight + (noon - half) * 60000, sets: midnight + (noon + half) * 60000 };
}

function changesAround(plan, now) {
    const today = new Date(now);
    const all = [];
    for (let i = -2; i <= 2; i++) {
        const day = minute => new Date(today.getFullYear(), today.getMonth(), today.getDate() + i, 0, minute);
        const light = plan.kind === "sun" ? sun(day(0), plan.place) : null;
        all.push({ at: light ? light.sets : day(plan.from).getTime(), on: true }, { at: light ? light.rises : day(plan.to).getTime(), on: false });
    }
    return all.sort((a, b) => a.at - b.at);
}

function stand(plan, lastPress, now) {
    if (plan.kind === "off")
        return { on: lastPress.on, level: lastPress.on ? 1 : 0, next: 0, at: now };
    const all = changesAround(plan, now);
    const i = all.filter(change => change.at <= now).length - 1;
    const pressed = k => lastPress.at >= all[k].at && lastPress.at < all[k + 1].at;
    const onAt = k => pressed(k) ? lastPress.on : all[k].on;
    const on = onAt(i);
    const gone = (now - all[i].at) / FADE;
    if (pressed(i) || onAt(i - 1) === on || gone >= 1)
        return { on: on, level: on ? 1 : 0, next: all[i + 1].at, at: now };
    return { on: on, level: on ? gone : 1 - gone, next: now + STEP, at: now };
}
