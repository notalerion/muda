// SPDX-License-Identifier: GPL-3.0-or-later
// From: https://github.com/end-4/dots-hyprland, onScreenKeyboard/layouts.js (GPL-3.0): keys by code and width. The letters come from the layout in use.
.pragma library

const LETTERS = codes => codes.map(code => ({ code: code, width: 1 }));
const BESIDE_SHIFT = 86;

const SHIFT = { mod: "shift", code: 42, icon: "shift" };
const ROWS = [
    [...LETTERS([41, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13]), { code: 14, width: 2, icon: "backspace" }],
    [{ code: 15, width: 1.5, icon: "keyboard_tab" }, ...LETTERS([16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27]), { code: 111, width: 1.5, text: "Del" }],
    [{ code: 58, width: 1.75, icon: "keyboard_capslock", caps: true }, ...LETTERS([30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 43]), { code: 28, width: 1.25, icon: "keyboard_return" }],
    [Object.assign({ width: 1.5 }, SHIFT), ...LETTERS([BESIDE_SHIFT, 44, 45, 46, 47, 48, 49, 50, 51, 52, 53]), { code: 103, width: 1, icon: "keyboard_arrow_up" }, Object.assign({ width: 1.5 }, SHIFT)],
    [
        { code: 1, width: 1, text: "Esc" },
        { mod: "ctrl", code: 29, width: 1.25, text: "Ctrl" },
        { mod: "super", code: 125, width: 1, text: "Win" },
        { mod: "alt", code: 56, width: 1.25, text: "Alt" },
        { code: 57, width: 4.25, space: true },
        { mod: "altgr", code: 100, width: 1.25, text: "AltGr" },
        { act: "layout", width: 1 },
        { code: 105, width: 1, icon: "keyboard_arrow_left" },
        { code: 108, width: 1, icon: "keyboard_arrow_down" },
        { code: 106, width: 1, icon: "keyboard_arrow_right" },
        { act: "hide", width: 1, icon: "keyboard_hide" }
    ]
];
const UNITS = 15;

function rowsFor(labels) {
    const others = new Set([].concat(...Object.keys(labels).filter(code => Number(code) !== BESIDE_SHIFT).map(code => labels[code].slice(0, 2))));
    const writesItsOwn = (labels[BESIDE_SHIFT] ?? []).slice(0, 2).some(text => text !== "" && !others.has(text));
    if (writesItsOwn)
        return ROWS;
    return ROWS.map(row => row.some(key => key.code === BESIDE_SHIFT)
        ? row.filter(key => key.code !== BESIDE_SHIFT).map((key, i) => i === 0 ? Object.assign({}, key, { width: key.width + 1 }) : key)
        : row);
}

function label(levels, shift, altgr, caps) {
    const [plain = "", shifted = ""] = levels ?? [];
    const letter = plain !== shifted && plain.toUpperCase() === shifted;
    const upper = letter && caps ? !shift : shift;
    return (levels ?? [])[(upper ? 1 : 0) + (altgr ? 2 : 0)] ?? "";
}

const OFF = 0, NEXT_KEY = 1, HELD = 2;

function nextMods(mods, name) {
    const after = { [OFF]: NEXT_KEY, [NEXT_KEY]: HELD, [HELD]: OFF };
    return Object.assign({}, mods, { [name]: after[mods[name] ?? OFF] });
}

function afterKey(mods) {
    return Object.keys(mods).reduce((out, name) => Object.assign(out, { [name]: mods[name] === HELD ? HELD : OFF }), {});
}

function codesOf(mods) {
    return [].concat(...ROWS).filter((key, i, all) => key.mod && mods[key.mod] > 0 && all.findIndex(k => k.mod === key.mod) === i).map(key => key.code);
}
