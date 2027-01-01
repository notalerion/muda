// SPDX-License-Identifier: GPL-3.0-or-later
// From: known.qml. Values only
.pragma library

const NOT_A_DEVICE = /virtual|power-button|sleep-button|video-bus|consumer-control|system-control|hotkeys|lid-switch|trackpoint/i;

// The engine has no Object.fromEntries
function gather(pairs) {
    const out = {};
    for (const [key, value] of pairs)
        out[key] = value;
    return out;
}

function without(table, key) {
    return gather(Object.entries(table ?? {}).filter(([name]) => name !== key));
}

function setsWithout(sets, screen) {
    return gather(Object.entries(sets ?? {}).filter(([name]) => !name.split(" + ").includes(screen)));
}

function sameKeys(a, b) {
    return a.length === b.length && a.every(k => b.includes(k));
}

function named(data, mark, key) {
    const text = JSON.stringify(data);
    if (!text.includes(mark))
        return null;
    const next = JSON.parse(text.split(mark).join(JSON.stringify(key).slice(1, -1)));
    if (next.sets)
        next.sets = gather(Object.entries(next.sets).map(([name, set]) => [name.split(" + ").sort().join(" + "), set]));
    return next;
}

function titleOf(name) {
    return name.replace(/-+/g, " ").replace(/\b\w/g, c => c.toUpperCase());
}

// Two devices of one name are NAME and NAME-1 in the order they came: getNameForNewDevice,
// https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/managers/input/InputManager.cpp#L2180
function miceOf(answer) {
    const names = list => (list ?? []).map(d => d.name);
    const all = [...names(answer.mice), ...names(answer.keyboards)];
    const model = name => {
        const first = name.replace(/-[12]$/, "");
        return all.includes(first) ? first : name;
    };
    const mice = names(answer.mice).filter(n => !/touchpad|trackpad|virtual|consumer-control|system-control/i.test(n));
    return [...new Set(mice.map(model))].map(name => ({ name, title: titleOf(name), names: [name, `${name}-1`, `${name}-2`] }));
}

// KEY of /proc/bus/input/devices is one number in words of 64 bits, the highest first:
// input_seq_print_bitmap, https://github.com/torvalds/linux/blob/v6.18/drivers/input/input.c
function holdButtonsOf(procText, names, chosen) {
    const keysOf = block => {
        const name = (/^N: Name="(.*)"$/m.exec(block)?.[1] ?? "").toLowerCase().replace(/[ ,]/g, "-");
        const words = (/^B: KEY=(.+)$/m.exec(block)?.[1] ?? "").trim().split(" ");
        return names.includes(name) ? parseInt((words[words.length - 5] ?? "0").slice(-6), 16) : 0;
    };
    const all = procText.split("\n\n").map(keysOf);
    const isThere = button => all.some(keys => keys & (1 << (button - 256)));
    return [274, 275, 276, 277, 278, 279].filter(button => button === 274 || button === chosen || isThere(button));
}

function splitMice(input) {
    const all = Object.entries(input ?? {});
    const isMouse = ([name, own]) => !/touchpad|trackpad/i.test(name) && (own.speed !== undefined || own.natural !== undefined);
    const valuesOf = own => gather([["speed", own.speed], ["naturalScroll", own.natural]].filter(([, value]) => value !== undefined));
    const others = own => gather(Object.entries(own).filter(([key]) => key !== "speed" && key !== "natural"));
    return {
        mice: gather(all.filter(isMouse).map(([name, own]) => [name, valuesOf(own)])),
        rest: gather(all.map(each => isMouse(each) ? [each[0], others(each[1])] : each).filter(([, own]) => Object.keys(own).length > 0))
    };
}

function devicesOf(answer) {
    const names = list => (list ?? []).map(d => d.name).filter(n => !NOT_A_DEVICE.test(n));
    const entry = (name, kind) => ({ name, kind, title: titleOf(name) });
    const pointers = names(answer.mice);
    return [
        ...pointers.map(n => entry(n, /touchpad|trackpad/i.test(n) ? "touchpad" : "mouse")),
        ...names(answer.keyboards).filter(n => !pointers.includes(n)).map(n => entry(n, "keyboard"))
    ];
}

function deviceLine(name, own, enabled) {
    const parts = [];
    if (typeof own.speed === "number")
        parts.push(`sensitivity = ${Math.max(-1, Math.min(1, own.speed)).toFixed(2)}`);
    if (typeof own.natural === "boolean")
        parts.push(`natural_scroll = ${own.natural}`);
    if (/^[a-z]{2,10}$/.test(own.layout ?? ""))
        parts.push(`kb_layout = "${own.layout}"`);
    if (enabled !== undefined)
        parts.push(`enabled = ${enabled}`);
    return /^[\w .:()+-]+$/.test(name) && parts.length > 0 ? `hl.device({ name = "${name}", ${parts.join(", ")} })` : "";
}
