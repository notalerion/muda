// SPDX-License-Identifier: GPL-3.0-or-later
// What the keys of the calculator do. Standard works left to right like Windows (2 + 3 × 4 = 20),
// Scientific knows precedence and brackets, Programmer whole numbers of 8 to 64 bits.
.pragma library
.import "decimal.js" as D

const EXACT = { precision: 60, rounding: 4, toExpNeg: -400, toExpPos: 400, modulo: 1 };
const Dec = D.module.exports.clone(EXACT);
const RANK = { "or": 1, "xor": 2, "and": 3, "lsh": 4, "rsh": 4, "+": 5, "−": 5, "×": 6, "÷": 6, "mod": 6, "^": 7, "root": 7, "log": 7, "exp": 8 };
const SIGN = { "root": "yroot", "log": "log base", "and": "AND", "or": "OR", "xor": "XOR", "lsh": "Lsh", "rsh": "Rsh", "mod": "Mod", "exp": ".e+" };
const FULL = new Dec(10).pow(-45);
// Numbers end at 1e10000, as in Windows
const LARGEST = 10000;
// decimal.js knows π to 1025 digits, its hyperbolic series grows with the value until the memory is full,
// and what throws inside it leaves its precision raised
const LARGEST_ANGLE = new Dec(10).pow(900);
const SERIES_ENDS = 100;
const ONE_IS_NOTHING = new Dec(10).pow(50);

function upTo(limit, f, large) {
    return v => v.abs().lte(limit) ? f(v) : large(v);
}
const sinh = upTo(SERIES_ENDS, v => v.sinh(), v => v.abs().exp().div(v.isNeg() ? -2 : 2));
const cosh = upTo(SERIES_ENDS, v => v.cosh(), v => v.abs().exp().div(2));
const tanh = upTo(SERIES_ENDS, v => v.tanh(), v => new Dec(v.isNeg() ? -1 : 1));
const asinh = upTo(ONE_IS_NOTHING, v => v.asinh(), v => v.abs().times(2).ln().times(v.isNeg() ? -1 : 1));
const acosh = upTo(ONE_IS_NOTHING, v => v.acosh(), v => v.times(2).ln());

function fail(text) {
    throw { said: text };
}

// Without the last digits, where sin(π) would leave a tiny rest
function clean(v) {
    if (!v.isFinite() || v.e >= LARGEST)
        fail(v.isNaN() ? "Invalid input" : "Overflow");
    return v.abs().lt(FULL) ? new Dec(0) : v.toSignificantDigits(Dec.precision);
}

const ONE = new Dec(1);
const UNIT = { "deg": "₀", "rad": "ᵣ", "grad": "₉" };

const near = v => v.toSignificantDigits(45);
const nonzero = v => v.isZero() ? fail("Cannot divide by zero") : v;
const above = v => v.lte(0) ? fail("Invalid input") : v;
const ratio = (a, b) => b.isZero() ? fail("Invalid input") : near(a.div(b));

function turned(f) {
    return (v, calc) => {
        if (v.abs().gt(LARGEST_ANGLE))
            fail("Invalid input");
        const r = near(f(calc.toRadians(v)));
        return r.abs().lt(FULL.times(1000)) ? new Dec(0) : r;
    };
}
const sin = turned(x => x.sin());
const cos = turned(x => x.cos());
const back = f => (v, calc) => near(calc.fromRadians(f(v)));

function factorial(v) {
    if (!v.isInteger() || v.isNeg())
        fail("Invalid input");
    if (v.gt(3248))
        fail("Overflow");
    let r = ONE;
    for (let i = 2; i <= v.toNumber(); i++)
        r = r.times(i);
    return r;
}

function sixtieths(by, minute, second) {
    return v => {
        const w = v.abs(), m = w.minus(w.floor()).times(by), s = m.minus(m.floor()).times(by);
        return w.floor().plus(m.floor().div(minute)).plus(s.div(second)).times(v.isNeg() ? -1 : 1);
    };
}

const UNARY = {
    "negate": ["negate", v => v.neg()],
    "sqr": ["sqr", v => v.times(v)],
    "cube": ["cube", v => v.pow(3)],
    "sqrt": ["√", v => v.isNeg() && !v.isZero() ? fail("Invalid input") : v.sqrt()],
    "cbrt": ["cuberoot", v => v.cbrt()],
    "inverse": ["1/", v => ONE.div(nonzero(v))],
    "abs": ["abs", v => v.abs()],
    "fact": ["fact", factorial],
    "10^": ["10 ^", v => new Dec(10).pow(v)],
    "2^": ["2 ^", v => new Dec(2).pow(v)],
    "e^": ["e ^", v => v.exp()],
    "log": ["log", v => near(above(v).log(10))],
    "ln": ["ln", v => above(v).ln()],
    "floor": ["floor", v => v.floor()],
    "ceil": ["ceil", v => v.ceil()],
    "dms": ["dms", sixtieths(60, 100, 10000)],
    "deg": ["degrees", sixtieths(100, 60, 3600)],
    "sin": ["sin₀", sin],
    "cos": ["cos₀", cos],
    "tan": ["tan₀", (v, calc) => ratio(sin(v, calc), cos(v, calc))],
    "sec": ["sec₀", (v, calc) => ratio(ONE, cos(v, calc))],
    "csc": ["csc₀", (v, calc) => ratio(ONE, sin(v, calc))],
    "cot": ["cot₀", (v, calc) => ratio(cos(v, calc), sin(v, calc))],
    "asin": ["sin₀⁻¹", back(v => v.asin())],
    "acos": ["cos₀⁻¹", back(v => v.acos())],
    "atan": ["tan₀⁻¹", back(v => v.atan())],
    "asec": ["sec₀⁻¹", back(v => ONE.div(nonzero(v)).acos())],
    "acsc": ["csc₀⁻¹", back(v => ONE.div(nonzero(v)).asin())],
    "acot": ["cot₀⁻¹", (v, calc) => v.isZero() ? calc.fromRadians(Dec.acos(0)) : back(x => ONE.div(x).atan())(v, calc)],
    "sinh": ["sinh", sinh],
    "cosh": ["cosh", cosh],
    "tanh": ["tanh", tanh],
    "asinh": ["sinh⁻¹", asinh],
    "acosh": ["cosh⁻¹", acosh],
    "atanh": ["tanh⁻¹", v => v.atanh()],
    "not": ["NOT", (v, calc) => calc.wrap(v.neg().minus(1))]
};

const BITS = { "and": (x, y) => x & y, "or": (x, y) => x | y, "xor": (x, y) => x ^ y };

const ACTS = {
    ".": c => c.point(), "=": c => c.equals(), "%": c => c.percent(), "CE": c => c.clearEntry(), "clear": c => c.reset(), "back": c => c.back(),
    "±": c => c.negate(), "(": c => c.open(), ")": c => c.close(), "e+": c => c.exponent(), "angle": c => c.turnAngle(), "bits": c => c.setBits(c.bits === 8 ? 64 : c.bits / 2)
};
const FAMILIES = { "fn": (c, name) => c.unary(name), "mem": (c, name) => c.remember(name), "const": (c, name) => c.constant(name), "base": (c, name) => c.setBase(Number(name)) };
const AFTER_ERROR = ["clear", "CE", "back", "=", ".", "angle", "bits"];
const NEEDS_MEMORY = ["mem:clear", "mem:recall", "list"];

// Groups of three, and the signs of the language
function grouped(text, point, group) {
    const m = text.match(/^(-?)(\d+)(\.?\d*)(e.*)?$/);
    return m ? m[1] + m[2].replace(/\B(?=(\d{3})+$)/g, group) + m[3].replace(".", point) + (m[4] || "") : text;
}

function groupedInBase(text, base, group) {
    if (base === 10)
        return text.replace(/\B(?=(\d{3})+$)/g, group);
    const padded = base === 2 && text !== "0" ? text.padStart(Math.ceil(text.length / 4) * 4, "0") : text;
    return padded.replace(base === 8 ? /\B(?=(.{3})+$)/g : /\B(?=(.{4})+$)/g, " ");
}

function Calculator() {
    this.mode = "standard";
    this.angle = "deg";
    this.base = 10;
    this.bits = 64;
    this.memory = [];
    this.history = [];
    this.reset();
}

Calculator.prototype = {
    reset: function () {
        this.entry = "0";       // what is being typed
        this.typing = false;
        this.value = new Dec(0);
        this.label = "";        // how the value reads in the line above, such as sqr(5)
        this.left = [];         // [{ v, t }, "+", { v, t }, "×"]
        this.outer = [];        // the lines before each open bracket
        this.fresh = true;      // no operand since the last operator
        this.repeat = null;     // = again does the last step again
        this.ended = "";        // the line after =
        this.error = "";
    },

    setMode: function (mode) {
        this.mode = mode;
        this.base = 10;
        this.reset();
    },

    press: function (key) {
        if (/^[0-9A-F]$/.test(key)) {
            if (parseInt(key, 16) < this.base)
                this.digit(key);
            return;
        }
        const [family, name] = key.split(":");
        const act = name ? FAMILIES[family] : ACTS[key];
        if (act)
            act(this, name);
        else
            this.binary(key);
    },

    can: function (key) {
        if (/^[0-9A-F]$/.test(key))
            return parseInt(key, 16) < this.base;
        if (NEEDS_MEMORY.includes(key))
            return this.memory.length > 0;
        return key === "." && this.mode === "programmer" ? false : !this.error || AFTER_ERROR.includes(key);
    },

    turnAngle: function () {
        const all = Object.keys(UNIT);
        this.angle = all[(all.indexOf(this.angle) + 1) % all.length];
    },

    get digits() {
        return this.mode === "standard" ? 16 : 32;
    },

    // --- Writing numbers ---
    plain: function (v) {
        if (this.mode === "programmer")
            return this.inBase(v, this.base);
        const r = v.toSignificantDigits(this.digits);
        if (!r.isZero() && (r.abs().gte(new Dec(10).pow(this.digits)) || r.abs().lt(new Dec(10).pow(-this.digits)) && r.precision() + -r.e - 1 > this.digits)) {
            const parts = r.toExponential().split("e");
            return (parts[0].includes(".") ? parts[0] : parts[0] + ".") + "e" + parts[1];
        }
        return r.toFixed(r.decimalPlaces() > this.digits ? this.digits : r.decimalPlaces());
    },

    pretty: function (text, point, group) {
        return this.mode === "programmer" ? groupedInBase(text, this.base, group) : grouped(text, point, group);
    },

    screen: function (point, group) {
        return this.error || this.pretty(this.typing ? this.entry : this.plain(this.value), point, group);
    },

    line: function (point, group) {
        const self = this;
        if (this.ended)
            return this.ended.replace(/-?\d+(\.\d+)?(e[+-]\d+)?/g, t => /^-?\d/.test(t) && self.base === 10 ? self.pretty(t, point, group) : t);
        const parts = this.outer.concat([this.left]).map(l => self.write(l));
        let text = parts.join(" ( ").trim();
        if (this.outer.length && !parts[0])
            text = "( " + parts.slice(1).join(" ( ").trim();
        if (this.label)
            text += " " + this.label;
        return text.trim().replace(/(^| )(-?\d+(\.\d+)?)(?= |$)/g, (all, gap, n) => gap + (self.base === 10 ? self.pretty(n, point, group) : n));
    },

    write: function (list) {
        return list.map(x => typeof x === "string" ? SIGN[x] || x : x.t).join(" ");
    },

    // --- Typing ---
    current: function () {
        if (this.typing) {
            this.value = this.mode === "programmer" ? this.wrap(this.fromBase(this.entry, this.base)) : new Dec(this.entry.replace(/[.]$/, "").replace(/e[+-]?$/, ""));
            this.typing = false;
        }
        return this.value;
    },

    operand: function () {
        const v = this.current();
        return { v: v, t: this.label || (this.mode === "programmer" ? this.inBase(v, this.base) : this.plain(v)) };
    },

    startNumber: function () {
        if (this.error || this.ended) {
            const kept = this.repeat;
            this.reset();
            this.repeat = kept;
        }
        if (!this.typing) {
            this.entry = "0";
            this.typing = true;
            this.label = "";
        }
        this.fresh = false;
    },

    digit: function (d) {
        this.startNumber();
        const exp = this.entry.indexOf("e") >= 0 && this.base === 10;
        if (this.mode === "programmer") {
            const next = this.entry === "0" ? d : this.entry + d;
            const v = this.fromBase(next.replace("-", ""), this.base);
            if (v.lt(this.base === 10 ? new Dec(2).pow(this.bits - 1) : new Dec(2).pow(this.bits)))
                this.entry = next;
            return;
        }
        if (exp ? this.entry.split(/e[+-]/)[1].length >= 4 : this.entry.replace(/[-.]/g, "").replace(/^0+/, "").length >= this.digits)
            return;
        this.entry = this.entry === "0" ? d : this.entry === "-0" ? "-" + d : /e[+-]0$/.test(this.entry) ? this.entry.slice(0, -1) + d : this.entry + d;
    },

    point: function () {
        if (this.mode === "programmer")
            return;
        this.startNumber();
        if (!/[.e]/.test(this.entry))
            this.entry += ".";
    },

    exponent: function () {
        if (this.typing && this.entry.indexOf("e") < 0)
            this.entry += (this.entry.includes(".") ? "" : ".") + "e+0";
    },

    back: function () {
        if (this.error)
            return this.reset();
        if (this.ended) {
            this.ended = "";
            return;
        }
        if (!this.typing)
            return;
        this.entry = /e[+-]\d$/.test(this.entry) ? this.entry.replace(/\.?e[+-]\d$/, "") : this.entry.slice(0, -1);
        if (this.entry === "" || this.entry === "-")
            this.entry = "0";
    },

    clearEntry: function () {
        if (this.error || this.ended)
            return this.reset();
        this.entry = "0";
        this.typing = true;
        this.label = "";
    },

    put: function (v, label) {
        this.value = clean(v);
        this.typing = false;
        this.fresh = false;
        this.label = label || "";
    },

    // --- Calculating ---
    apply: function (op, a, b) {
        if (this.mode === "programmer")
            return this.applyBits(op, a, b);
        switch (op) {
        case "+": return clean(a.plus(b));
        case "−": return clean(a.minus(b));
        case "×": return clean(a.times(b));
        case "÷":
            if (b.isZero())
                fail(a.isZero() ? "Result is undefined" : "Cannot divide by zero");
            return clean(a.div(b));
        case "mod":
            if (b.isZero())
                fail("Result is undefined");
            // The result has the sign of the divisor
            return clean(a.minus(b.times(a.div(b).floor())));
        case "^": return clean(this.power(a, b));
        case "root":
            if (b.isZero())
                fail("Invalid input");
            if (a.isNeg() && b.isInteger() && !b.mod(2).isZero())
                return clean(this.power(a.neg(), new Dec(1).div(b)).neg());
            return clean(this.power(a, new Dec(1).div(b)));
        case "log": return clean(a.ln().div(b.ln()));
        case "exp": return clean(a.times(new Dec(10).pow(b)));
        }
        return b;
    },

    power: function (a, b) {
        if (a.isZero() && b.isNeg())
            fail("Cannot divide by zero");
        const v = a.pow(b);
        const near = v.toSignificantDigits(50);
        return near.isInteger() ? near : v;     // √ of 16 is 4, not 3.999…
    },

    // Works out all steps that bind at least as strongly as rank, from the left
    fold: function (list, rank) {
        const self = this, done = [];
        const reduce = function (r) {
            while (done.length >= 3 && (self.mode === "standard" || RANK[done[done.length - 2]] >= r)) {
                const b = done.pop(), op = done.pop(), a = done.pop();
                done.push({ v: self.apply(op, a.v, b.v), t: "" });
            }
        };
        for (const x of list) {
            if (typeof x === "string")
                reduce(RANK[x]);
            done.push(x);
        }
        reduce(rank);
        return done[done.length - 1].v;
    },

    guard: function (what) {
        if (this.error)
            return;
        try {
            what.call(this);
        } catch (e) {
            Dec.set(EXACT);
            this.error = e?.said ?? "Invalid input";
            this.typing = false;
        }
    },

    binary: function (op) {
        this.guard(function () {
            if (this.ended) {
                this.ended = "";
                this.left = [];
                this.label = "";
                this.fresh = false;
            }
            if (this.fresh && this.left.length) {   // another operator instead of the last one
                this.left[this.left.length - 1] = op;
                return;
            }
            this.left.push(this.operand());
            // What can already be worked out shows as the number; the line above keeps every step
            const v = this.fold(this.left, RANK[op]);
            if (this.mode === "standard")
                this.left = [{ v: v, t: this.plain(v) }];
            this.left.push(op);
            this.value = v;
            this.label = "";
            this.fresh = true;
        });
    },

    equals: function () {
        this.guard(function () {
            if (this.ended || !this.left.length && !this.outer.length && this.repeat) {
                const a = this.operand();
                if (!this.repeat) {
                    this.ended = a.t + " =";
                    return;
                }
                this.value = this.apply(this.repeat.op, a.v, this.repeat.v);
                this.finish(a.t + " " + (SIGN[this.repeat.op] || this.repeat.op) + " " + this.repeat.t + " =");
                return;
            }
            while (this.outer.length)
                this.close();
            const last = this.operand();
            const op = this.left[this.left.length - 1];
            this.repeat = op ? { op: op, v: last.v, t: last.t } : null;
            this.left.push(last);
            const text = this.write(this.left) + " =";
            this.value = clean(this.fold(this.left, 0));
            this.finish(text);
        });
    },

    finish: function (text) {
        this.ended = text;
        this.left = [];
        this.label = "";
        this.fresh = false;
        this.history.unshift({ line: text, v: this.value, t: this.plain(this.value) });
        this.history.length = Math.min(this.history.length, 20);
    },

    open: function () {
        if (this.error || this.outer.length >= 25)
            return;
        if (this.ended)
            this.reset();
        this.outer.push(this.left);
        this.left = [];
        this.put(new Dec(0));
        this.fresh = true;
    },

    close: function () {
        if (!this.outer.length)
            return;
        this.guard(function () {
            this.left.push(this.operand());
            const text = "( " + this.write(this.left) + " )";
            const v = this.fold(this.left, 0);
            this.left = this.outer.pop();
            this.put(v, text);
        });
    },

    percent: function () {
        this.guard(function () {
            const v = this.current();
            const op = this.left[this.left.length - 1];
            if (!op)
                return this.put(new Dec(0), "0");
            const r = op === "+" || op === "−" ? this.left[0].v.times(v).div(100) : v.div(100);
            this.put(r, this.plain(r));
        });
    },

    negate: function () {
        if (this.typing && this.mode !== "programmer") {
            if (/e[+-]/.test(this.entry))
                this.entry = this.entry.replace(/e([+-])/, (all, s) => s === "+" ? "e-" : "e+");
            else if (this.entry !== "0")
                this.entry = this.entry[0] === "-" ? this.entry.slice(1) : "-" + this.entry;
            return;
        }
        this.unary("negate");
    },

    toRadians: function (v) {
        return this.angle === "rad" ? v : v.times(Dec.acos(-1)).div(this.angle === "deg" ? 180 : 200);
    },

    fromRadians: function (v) {
        return this.angle === "rad" ? v : v.times(this.angle === "deg" ? 180 : 200).div(Dec.acos(-1));
    },

    unary: function (name) {
        this.guard(function () {
            if (this.ended) {
                this.ended = "";
                this.left = [];
            }
            const a = this.operand();
            const [label, of] = UNARY[name];
            const v = of(a.v, this);
            // Brackets of the label itself are enough: sin₀((1+2)) reads badly
            this.put(this.mode === "programmer" ? this.wrap(v) : v, `${label.replace("₀", UNIT[this.angle])}( ${a.t.replace(/^\( (.*) \)$/, "$1")} )`);
        });
    },

    constant: function (name) {
        this.startNumber();
        this.put(name === "pi" ? Dec.acos(-1) : name === "e" ? new Dec(1).exp() : Dec.random(32));
    },

    // --- Memory ---
    remember: function (how, index) {
        this.guard(function () {
            const i = index || 0;
            if (how === "clear")
                this.memory = index === undefined ? [] : this.memory.filter((m, n) => n !== index);
            else if (how === "store")
                this.memory = [this.current()].concat(this.memory);
            else if (how === "recall") {
                if (this.memory.length) {
                    this.startNumber();
                    this.put(this.memory[i]);
                }
            } else {
                const v = this.current();
                const list = this.memory.length ? this.memory.slice() : [new Dec(0)];
                list[i] = clean(how === "add" ? list[i].plus(v) : list[i].minus(v));
                this.memory = list;
            }
        });
    },

    recallHistory: function (i) {
        const h = this.history[i];
        this.reset();
        this.value = h.v;
        this.ended = h.line;
        this.fresh = false;
    },

    paste: function (text) {
        const t = text.trim().replace(/\s/g, "");
        if (this.mode === "programmer") {
            const digits = "0123456789ABCDEF".slice(0, this.base);
            const up = t.toUpperCase().replace(/^0X/, "");
            if (up && up.split("").every(c => digits.includes(c)) && up.length <= 64) {
                this.startNumber();
                this.put(this.wrap(this.fromBase(up, this.base)));
            }
            return;
        }
        // 1.234,5 and 1,234.5: the last sign is the decimal one
        const m = t.match(/^-?[\d.,]*\d[\d.,]*(e[+-]?\d{1,4})?$/i);
        if (!m)
            return;
        const at = Math.max(t.lastIndexOf("."), t.lastIndexOf(","));
        const once = at >= 0 && t.split(t[at]).length === 2;
        const n = once ? t.slice(0, at).replace(/[.,]/g, "") + "." + t.slice(at + 1) : t.replace(/[.,]/g, "");
        try {
            const v = new Dec(n);
            this.startNumber();
            this.guard(function () {
                this.put(v);
            });
        } catch (e) {}
    },

    // --- Programmer ---
    wrap: function (v) {
        const size = new Dec(2).pow(this.bits);
        let r = v.trunc().mod(size);
        if (r.isNeg())
            r = r.plus(size);
        return r.gte(size.div(2)) ? r.minus(size) : r.plus(0);
    },

    unsigned: function (v) {
        return v.isNeg() && !v.isZero() ? v.plus(new Dec(2).pow(this.bits)) : v;
    },

    binaryText: function (v) {
        let r = this.unsigned(v), text = "";
        const chunk = new Dec(65536);
        for (let i = 0; i < 4; i++) {
            const q = r.div(chunk).floor();
            text = r.minus(q.times(chunk)).toNumber().toString(2).padStart(16, "0") + text;
            r = q;
        }
        return text.slice(64 - this.bits);
    },

    fromBase: function (text, base) {
        const minus = text[0] === "-";
        let r = new Dec(0);
        for (const c of minus ? text.slice(1) : text)
            r = r.times(base).plus(parseInt(c, 16));
        return minus ? r.neg() : r;
    },

    inBase: function (v, base) {
        const w = this.wrap(v);
        if (base === 10)
            return w.toFixed(0);
        const two = this.binaryText(w), n = base === 16 ? 4 : base === 8 ? 3 : 1;
        const full = two.padStart(Math.ceil(two.length / n) * n, "0");
        let text = "";
        for (let i = 0; i < full.length; i += n)
            text += parseInt(full.slice(i, i + n), 2).toString(16).toUpperCase();
        return text.replace(/^0+(?=.)/, "");
    },

    applyBits: function (op, a, b) {
        if (op === "÷" || op === "mod") {
            if (b.isZero())
                fail(op === "mod" || a.isZero() ? "Result is undefined" : "Cannot divide by zero");
            const q = a.div(b).trunc();
            return this.wrap(op === "÷" ? q : a.minus(q.times(b)));
        }
        if (op === "lsh" || op === "rsh") {
            if (b.isNeg() || b.gte(this.bits))
                fail("Result is undefined");
            const k = new Dec(2).pow(b);
            return this.wrap(op === "lsh" ? a.times(k) : a.div(k).floor());
        }
        if (op in BITS) {
            const x = this.binaryText(a), y = this.binaryText(b);
            let r = "";
            for (let i = 0; i < x.length; i++)
                r += BITS[op](Number(x[i]), Number(y[i]));
            return this.wrap(this.fromBase(r, 2));
        }
        return this.wrap(op === "+" ? a.plus(b) : op === "−" ? a.minus(b) : a.times(b));
    },

    setBase: function (base) {
        this.current();
        this.base = base;
    },

    setBits: function (bits) {
        this.current();
        this.bits = bits;
        this.value = this.wrap(this.value);
    },

    values: function () {
        const v = this.error ? new Dec(0) : this.typing ? this.wrap(this.fromBase(this.entry, this.base)) : this.value;
        return [16, 10, 8, 2].map(b => ({ base: b, text: groupedInBase(this.inBase(v, b), b, ",") }));
    }
};
