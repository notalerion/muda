// SPDX-License-Identifier: GPL-3.0-or-later
// The sums of the equaliser: the curve that is heard, how far it is lowered, and the filter as PipeWire reads it.
.pragma library

// An octave apart, so they stand evenly on a drawn axis
var bands = [31.25, 62.5, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];
var labels = ["31", "62", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"];
var range = 12;
var rate = 48000;
var q = 1.41;

var positions = {
    "mono": "MONO", "front-left": "FL", "front-right": "FR", "front-center": "FC", "lfe": "LFE",
    "rear-left": "RL", "rear-right": "RR", "rear-center": "RC", "side-left": "SL", "side-right": "SR",
    "front-left-of-center": "FLC", "front-right-of-center": "FRC"
};

function flat() {
    return bands.map(() => 0);
}

// Ten numbers within the limits, or null
function clean(gains) {
    if (!Array.isArray(gains) || gains.length !== bands.length || !gains.every(g => typeof g === "number" && isFinite(g)))
        return null;
    return gains.map(g => Math.round(Math.max(-range, Math.min(range, g)) * 10) / 10);
}

// A name from outside: short, one line, nothing a text field could take for markup
function cleanName(name) {
    return String(name ?? "").replace(/[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u2028-\u202e\u2066-\u2069<>&]/g, "").trim().slice(0, 40);
}

// How many dB one bell adds at f, by the formula PipeWire's bq_peaking uses (RBJ Audio EQ Cookbook)
function bell(f, center, gain) {
    if (gain === 0)
        return 0;
    const A = Math.pow(10, gain / 40), w0 = 2 * Math.PI * center / rate, w = 2 * Math.PI * f / rate;
    const alpha = Math.sin(w0) / (2 * q), c = -2 * Math.cos(w0);
    const size = (b0, b1, b2) => {
        const re = b0 + b1 * Math.cos(w) + b2 * Math.cos(2 * w), im = b1 * Math.sin(w) + b2 * Math.sin(2 * w);
        return re * re + im * im;
    };
    return 10 * Math.log10(size(1 + alpha * A, c, 1 - alpha * A) / size(1 + alpha / A, c, 1 - alpha / A));
}

function at(gains, f) {
    return bands.reduce((sum, center, i) => sum + bell(f, center, gains[i]), 0);
}

// The curve from half an octave below the first band to half an octave above the last
function curve(gains, points) {
    const out = [];
    for (let i = 0; i < points; i++)
        out.push(at(gains, 31.25 * Math.pow(2, i / (points - 1) * 10 - 0.5)));
    return out;
}

// By how much all of it goes down, so that no tone comes out louder than it went in
function lowering(gains) {
    return Math.ceil(Math.max(0, ...curve(gains, 161)) * 10) / 10;
}

var partners = { FL: "FR", RL: "RR", SL: "SR", FLC: "FRC" };

function placesOf(channelMap) {
    const places = channelMap.split(",").map(c => positions[c.trim()]);
    return places.length === 0 || places.includes(undefined) ? null : places;
}

function joined(list, make) {
    return [].concat(...list.map(make));
}

function channelsLevelledTogether(places) {
    const led = place => places.some(p => partners[p] === place);
    return places.map((p, c) => [c, places.indexOf(partners[p])].filter(i => i >= 0)).filter(g => !led(places[g[0]]));
}

function values(places, gains, evened) {
    return [
        ...joined(places, (p, c) => [[`pre_${c}:Gain`, -lowering(gains)], ...gains.map((g, i) => [`b${i}_${c}:Gain`, g])]),
        ...(evened === null ? [] : channelsLevelledTogether(places).map((g, i) => [`wanted_${i}:Add`, evened ? 1 : 0]))
    ];
}

// For `pw-cli set-param ID Props`
function params(channelMap, gains, evened) {
    return `{ params = [ ${values(placesOf(channelMap), gains, evened).map(v => `"${v[0]}" ${v[1].toFixed(2)}`).join(" ")} ] }`;
}

function node(name, label, control) {
    return { type: "builtin", name, label, control };
}

// From: https://github.com/swh/ladspa sc4_1882, fast_lookahead_limiter_1913. Both jump when a value of theirs
// changes, the limiter comes 5 ms late: so they run beside the untouched sound and `wanted` fades across
function leveller(group, index) {
    const n = name => `${name}_${index}`;
    const each = make => joined(group, make);
    const last = `b${bands.length - 1}`;
    return {
        nodes: [
            { type: "ladspa", name: n("comp"), plugin: "sc4_1882", label: "sc4", control: { "RMS/peak": 0, "Attack time (ms)": 10, "Release time (ms)": 400, "Threshold level (dB)": -30, "Ratio (1:n)": 3, "Knee radius (dB)": 6, "Makeup gain (dB)": 10 } },
            { type: "ladspa", name: n("top"), plugin: "fast_lookahead_limiter_1913", label: "fastLookaheadLimiter", control: { "Input gain (dB)": 0, "Limit (dB)": -6, "Release time (s)": 0.2 } },
            node(n("wanted"), "linear", { Mult: 0, Add: 0 }),
            node(n("wet"), "bq_lowpass", { Freq: 40, Q: 0.707 }),
            node(n("dry"), "linear", { Mult: -1, Add: 1 }),
            ...each(c => [
                Object.assign(node(`wait_${c}`, "delay", { "Delay (s)": 0.005 }), { config: { "max-delay": 0.01 } }),
                node(`plain_${c}`, "mult", {}),
                node(`evened_${c}`, "mult", {}),
                node(`out_${c}`, "mixer", {})
            ])
        ],
        links: [
            [`${last}_${group[0]}:Out`, `${n("wanted")}:In`],
            [`${n("wanted")}:Out`, `${n("wet")}:In`],
            [`${n("wet")}:Out`, `${n("dry")}:In`],
            ...["Left", "Right"].map((side, i) => [`${last}_${group[i] ?? group[0]}:Out`, `${n("comp")}:${side} input`]),
            [`${n("comp")}:Left output`, `${n("top")}:Input 1`],
            [`${n("comp")}:Right output`, `${n("top")}:Input 2`],
            ...each((c, side) => [
                [`${last}_${c}:Out`, `wait_${c}:In`],
                [`wait_${c}:Out`, `plain_${c}:In 1`],
                [`${n("dry")}:Out`, `plain_${c}:In 2`],
                [`${n("top")}:Output ${side + 1}`, `evened_${c}:In 1`],
                [`${n("wet")}:Out`, `evened_${c}:In 2`],
                [`plain_${c}:Out`, `out_${c}:In 1`],
                [`evened_${c}:Out`, `out_${c}:In 2`]
            ])
        ]
    };
}

// `evened` null: the leveller is not installed, the equaliser stands alone
function graph(places, gains, evened) {
    // A high shelf from 0 Hz moves everything: PipeWire's own way of a preamp
    const names = ["pre", ...bands.map((f, i) => `b${i}`)];
    const levellers = evened === null ? [] : channelsLevelledTogether(places).map(leveller);
    const nodes = [
        ...joined(places, (p, c) => [node(`pre_${c}`, "bq_highshelf", { Freq: 0, Q: 1 }), ...bands.map((f, i) => node(`b${i}_${c}`, "bq_peaking", { Freq: f, Q: q }))]),
        ...joined(levellers, l => l.nodes)
    ];
    for (const [target, value] of values(places, gains, evened)) {
        const [name, port] = target.split(":");
        nodes.find(n => n.name === name).control[port] = Number(value.toFixed(2));
    }
    const links = [
        ...joined(places, (p, c) => names.slice(1).map((n, i) => [`${names[i]}_${c}:Out`, `${n}_${c}:In`])),
        ...joined(levellers, l => l.links)
    ];
    return {
        nodes,
        links: links.map(([output, input]) => ({ output, input })),
        inputs: places.map((p, c) => `pre_${c}:In`),
        outputs: places.map((p, c) => evened === null ? `${names[names.length - 1]}_${c}:Out` : `out_${c}:Out`)
    };
}

// A program of its own with one filter. WirePlumber puts a "smart" filter between the programs and its
// device by itself, so the device the user sees and chooses stays the real one.
// Null for a device whose channels have no place, such as a studio card in its raw mode
function config(sink, channelMap, gains, evened) {
    const places = placesOf(channelMap);
    if (!places)
        return null;
    const text = JSON.stringify, group = text(`muda-eq-${sink}`);
    return `  { name = libpipewire-module-filter-chain args = {
    node.description = "Equaliser" media.name = "Equaliser"
    filter.graph = ${text(graph(places, gains, evened))}
    audio.channels = ${places.length} audio.position = [ ${places.join(" ")} ]
    capture.props = {
      node.name = ${text(`muda-eq.${sink}`)} media.class = Audio/Sink node.link-group = ${group}
      filter.smart = true filter.smart.name = ${text(`muda-eq.${sink}`)} filter.smart.target = { node.name = ${text(sink)} }
      filter.smart.after = [ ${text(`muda-both.${sink}`)} ]
      priority.session = 0 state.restore-props = false
    }
    playback.props = {
      node.name = ${text(`muda-eq-out.${sink}`)} node.passive = true node.link-group = ${group}
      stream.dont-remix = true state.restore-props = false
    }
  } }`;
}
