// SPDX-License-Identifier: GPL-3.0-or-later
// Reads y = f(x) and works it out. A small parser of our own: nothing typed is ever run as code.
.pragma library

const FUNCTIONS = {
    "asin": Math.asin, "acos": Math.acos, "atan": Math.atan, "sinh": Math.sinh, "cosh": Math.cosh, "tanh": Math.tanh,
    "sin": Math.sin, "cos": Math.cos, "tan": Math.tan, "sec": v => 1 / Math.cos(v), "csc": v => 1 / Math.sin(v), "cot": v => 1 / Math.tan(v),
    "sqrt": Math.sqrt, "cbrt": Math.cbrt, "√": Math.sqrt, "abs": Math.abs, "exp": Math.exp, "ln": Math.log, "log": Math.log10,
    "floor": Math.floor, "ceil": Math.ceil, "sign": Math.sign
};
const VALUES = { "pi": Math.PI, "π": Math.PI, "e": Math.E };
const WORDS = Object.keys(FUNCTIONS).concat(Object.keys(VALUES), ["x"]).sort((a, b) => b.length - a.length);

function split(text) {
    let rest = text.toLowerCase().replace(/^\s*(y|f\s*\(\s*x\s*\))\s*=/, "").replace(/×|·/g, "*").replace(/÷/g, "/").replace(/−/g, "-").replace(/²/g, "^2").replace(/³/g, "^3").replace(/,/g, ".").replace(/\s+/g, " ").trim();
    const out = [];
    while (rest) {
        const n = rest.match(/^(\d+\.?\d*|\.\d+)/);
        const w = n ? n[0] : "+-*/^()".includes(rest[0]) ? rest[0] : WORDS.find(k => rest.startsWith(k));
        if (!w)
            return null;
        out.push(n ? Number(w) : w);
        rest = rest.slice(w.length).trim();
    }
    return out;
}

// A function of x, or null when the text is not one
function compile(text) {
    const t = split(text);
    if (!t || !t.length || t.length > 500)
        return null;
    let i = 0;
    const is = s => t[i] === s;

    function sum() {
        let a = product();
        while (is("+") || is("-")) {
            const plus = t[i++] === "+", l = a, r = product();
            a = plus ? x => l(x) + r(x) : x => l(x) - r(x);
        }
        return a;
    }
    function product() {
        let a = signed();
        while (i < t.length && !is("+") && !is("-") && !is(")")) {
            const by = is("/"), l = a;
            if (is("^"))
                throw "";
            if (by || is("*"))
                i++;                        // else 2x, 3(x+1)
            const r = signed();
            a = by ? x => l(x) / r(x) : x => l(x) * r(x);
        }
        return a;
    }
    function signed() {
        if (is("-")) {
            i++;
            const a = signed();
            return x => -a(x);
        }
        if (is("+")) {
            i++;
            return signed();
        }
        return power();
    }
    function power() {
        const a = single();
        if (!is("^"))
            return a;
        i++;
        const b = signed();                 // 2^-x, and 2^x^2 from the right
        return x => Math.pow(a(x), b(x));
    }
    function single() {
        const k = t[i++];
        if (typeof k === "number")
            return () => k;
        if (k === "x")
            return x => x;
        if (k in VALUES)
            return () => VALUES[k];
        if (k === "(") {
            const a = sum();
            if (t[i++] !== ")")
                throw "";
            return a;
        }
        if (!(k in FUNCTIONS))
            throw "";
        const f = FUNCTIONS[k];
        const a = is("(") ? single() : signed();    // sin(x)^2 is (sin x)^2, sin x^2 is sin(x^2)
        return x => f(a(x));
    }

    try {
        const f = sum();
        return i === t.length ? f : null;
    } catch (e) {
        if (e === "")
            return null;
        throw e;
    }
}

// 1, 2 or 5 times a power of ten: the lines of the grid, about `pixels` apart
function step(perPixel, pixels) {
    const raw = perPixel * pixels, ten = Math.pow(10, Math.floor(Math.log10(raw)));
    return ten * (raw / ten > 5 ? 10 : raw / ten > 2 ? 5 : raw / ten > 1 ? 2 : 1);
}

// Between two points one pixel apart: does the curve jump there, as tan x does, or is it only steep?
function jumps(f, a, b, tall) {
    let l = f(a), r = f(b);
    const first = Math.abs(r - l);
    if (first < tall)
        return false;
    for (let n = 0; n < 30; n++) {
        const m = (a + b) / 2, v = f(m);
        if (!isFinite(v))
            return true;
        if (Math.abs(v - l) > Math.abs(r - v)) {
            b = m;
            r = v;
        } else {
            a = m;
            l = v;
        }
    }
    return Math.abs(r - l) > first / 4;
}
