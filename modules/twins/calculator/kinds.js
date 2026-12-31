// SPDX-License-Identifier: GPL-3.0-or-later
// From: Keypad.qml and calculator.qml
// Which kinds of calculator there are; for those with keys: which stand where, what they show and what the keyboard gives
.pragma library

const KINDS = [
    { group: "Calculator" },
    { id: "standard", text: "Standard", page: "keys", alt: Qt.Key_1 },
    { id: "scientific", text: "Scientific", page: "keys", alt: Qt.Key_2 },
    { id: "graphing", text: "Graphing", page: "graph" },
    { id: "programmer", text: "Programmer", page: "keys", alt: Qt.Key_4 },
    { id: "date", text: "Date calculation", page: "date", alt: Qt.Key_5 },
    { group: "Converter" },
    { id: "currency", text: "Currency", page: "units" },
    { id: "volume-unit", text: "Volume", page: "units" },
    { id: "length", text: "Length", page: "units" },
    { id: "weight", text: "Weight and mass", page: "units" },
    { id: "temperature", text: "Temperature", page: "units" },
    { id: "energy", text: "Energy", page: "units" },
    { id: "area", text: "Area", page: "units" },
    { id: "speed", text: "Speed", page: "units" },
    { id: "time", text: "Time", page: "units" },
    { id: "power", text: "Power", page: "units" },
    { id: "data", text: "Data", page: "units" },
    { id: "pressure", text: "Pressure", page: "units" },
    { id: "angle", text: "Angle", page: "units" }
];

function kindOf(id) {
    return KINDS.find(k => k.id === id);
}

const KEYS = {
    "clear": { t: "C", size: 14 }, "CE": { t: "CE", size: 14 }, "back": { i: "backspace" },
    "=": { i: "equals", main: true }, "+": { i: "plus" }, "−": { i: "subtract" }, "×": { i: "multiply" }, "÷": { i: "divide" },
    ".": { t: ".", num: true }, "±": { t: "+/−", num: true }, "%": { t: "%" }, "(": { t: "(" }, ")": { t: ")" },
    "2nd": { t: "2", sup: "nd" }, "hyp": { t: "hyp" }, "e+": { t: "exp", size: 14 }, "mod": { t: "mod", size: 14 },
    "^": { t: "x", serif: true, sup: "y" }, "root": { b: "y", t: "√x", serif: true }, "log": { t: "logᵧx", size: 14 },
    "const:pi": { t: "π" }, "const:e": { t: "e" }, "const:rand": { t: "rand" },
    "fn:sqr": { t: "x", serif: true, sup: "2" }, "fn:cube": { t: "x", serif: true, sup: "3" }, "fn:inverse": { b: "1", t: "⁄x", serif: true },
    "fn:sqrt": { b: "2", t: "√x", serif: true }, "fn:cbrt": { b: "3", t: "√x", serif: true }, "fn:fact": { t: "n!" },
    "fn:10^": { t: "10", sup: "x" }, "fn:2^": { t: "2", sup: "x" }, "fn:e^": { t: "e", sup: "x" }, "fn:log": { t: "log", size: 14 }, "fn:ln": { t: "ln", size: 14 },
    "fn:abs": { t: "|x|" }, "fn:floor": { t: "⌊x⌋" }, "fn:ceil": { t: "⌈x⌉" }, "fn:dms": { t: "→dms" }, "fn:deg": { t: "→deg" },
    "and": { t: "AND" }, "or": { t: "OR" }, "xor": { t: "XOR" }, "fn:not": { t: "NOT" }, "lsh": { t: "≪" }, "rsh": { t: "≫" },
    "mem:clear": { t: "MC" }, "mem:recall": { t: "MR" }, "mem:add": { t: "M+" }, "mem:subtract": { t: "M−" }, "mem:store": { t: "MS" }, "list": { t: "M" }
};
for (const h of ["", "h"]) {
    for (const name of ["sin", "cos", "tan", "sec", "csc", "cot"]) {
        KEYS[`fn:${name}${h}`] = { t: name + h };
        KEYS[`fn:a${name}${h}`] = { t: name + h, sup: "-1" };
    }
}

function isDigit(key) {
    return /^[0-9A-F]$/.test(key);
}

function faceOf(key) {
    return isDigit(key) ? { t: key, num: true, digit: true } : KEYS[key] ?? { t: "" };
}

function keysOf(layout, second) {
    return layout.trim().split(/\s+/).map(k => k.split("|")).map(([first, afterSecond]) => second && afterSecond || first);
}

function trigonometry(second, hyp) {
    const key = (name, h) => `fn:${second ? "a" : ""}${name}${h ? "h" : ""}`;
    return ["2nd", ...["sin", "cos", "tan"].map(n => key(n, hyp)), "hyp", ...["sec", "csc", "cot"].map(n => key(n, false))];
}

const PANELS = {
    "Trigonometry": { columns: 4, keys: trigonometry, off: hyp => hyp ? ["sec", "csc", "cot"].reduce((all, n) => all.concat(`fn:${n}`, `fn:a${n}`), []) : [] },
    "Function": { columns: 3, keys: () => ["fn:abs", "fn:floor", "fn:ceil", "const:rand", "fn:dms", "fn:deg"] },
    "Bitwise": { columns: 2, keys: () => ["and", "or", "fn:not", "xor"] }
};

const TYPED = { "+": "+", "-": "−", "*": "×", "/": "÷", "=": "=", ".": ".", ",": "." };
const PRESSED = { [Qt.Key_Return]: "=", [Qt.Key_Enter]: "=", [Qt.Key_Escape]: "clear", [Qt.Key_Delete]: "CE", [Qt.Key_Backspace]: "back", [Qt.Key_F9]: "±" };
const WITH_CONTROL = { [Qt.Key_M]: "mem:store", [Qt.Key_P]: "mem:add", [Qt.Key_Q]: "mem:subtract", [Qt.Key_R]: "mem:recall", [Qt.Key_L]: "mem:clear" };

const PADS = {
    "standard": {
        columns: 4, wholeParts: 420, numberParts: 70, digits: 18, drops: [],
        memory: [["mem:clear", 1], ["mem:recall", 1], ["mem:add", 1], ["mem:subtract", 1], ["mem:store", 1], ["list", 1]],
        typed: { "%": "%", "@": "fn:sqrt", "Q": "fn:sqr", "R": "fn:inverse" },
        layout: `% CE clear back
                 fn:inverse fn:sqr fn:sqrt ÷
                 7 8 9 ×
                 4 5 6 −
                 1 2 3 +
                 ± 0 . =`
    },
    "scientific": {
        columns: 5, wholeParts: 480, numberParts: 70, digits: 16, angle: true, drops: ["Trigonometry", "Function"],
        memory: [["mem:clear", 1], ["mem:recall", 1], ["mem:add", 1], ["mem:subtract", 1], ["mem:store", 1], ["list", 1]],
        typed: { "%": "mod", "(": "(", ")": ")", "^": "^", "!": "fn:fact", "@": "fn:sqrt", "Q": "fn:sqr", "R": "fn:inverse", "P": "const:pi", "S": "fn:sin", "O": "fn:cos", "T": "fn:tan", "L": "fn:log", "N": "fn:ln" },
        layout: `2nd const:pi const:e clear back
                 fn:sqr|fn:cube fn:inverse fn:abs e+ mod
                 fn:sqrt|fn:cbrt ( ) fn:fact ÷
                 ^|root 7 8 9 ×
                 fn:10^|fn:2^ 4 5 6 −
                 fn:log|log 1 2 3 +
                 fn:ln|fn:e^ ± 0 . =`
    },
    "programmer": {
        columns: 5, wholeParts: 520, numberParts: 56, digits: 16, bases: true, drops: ["Bitwise"],
        memory: [["bits", 2], ["mem:store", 1], ["list", 1]],
        typed: { "%": "mod", "(": "(", ")": ")", "&": "and", "|": "or", "^": "xor", "<": "lsh", ">": "rsh", "~": "fn:not" },
        layout: `A lsh rsh clear back
                 B ( ) mod ÷
                 C 7 8 9 ×
                 D 4 5 6 −
                 E 1 2 3 +
                 F ± 0 . =`
    }
};

function converterKeys(withSign) {
    return keysOf(`- CE back 7 8 9 4 5 6 1 2 3 ${withSign ? "±" : "-"} 0 .`);
}

function keyFor(kind, code, text) {
    const sign = text.toUpperCase();
    const letters = PADS[kind]?.bases ? isDigit(sign) : /^[0-9]$/.test(sign);
    return PRESSED[code] ?? (letters ? sign : TYPED[sign] ?? PADS[kind]?.typed[sign] ?? "");
}
