// SPDX-License-Identifier: GPL-3.0-or-later
// The sums of the equaliser: the curve that is heard, how far it is lowered, and the filter as PipeWire reads it.
// Same file in shell/profiles/services and prototype/profiles/services.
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

function values(gains) {
    return [["pre:Gain", -lowering(gains)], ...gains.map((g, i) => [`b${i}:Gain`, g])];
}

// For `pw-cli set-param ID Props`
function params(gains) {
    return `{ params = [ ${values(gains).map(v => `"${v[0]}" ${v[1].toFixed(2)}`).join(" ")} ] }`;
}

// A program of its own with one filter. WirePlumber puts a "smart" filter between the programs and its
// device by itself, so the device the user sees and chooses stays the real one.
// Null for a device whose channels have no place, such as a studio card in its raw mode
function config(sink, channelMap, gains) {
    const places = channelMap.split(",").map(c => positions[c.trim()]);
    if (places.length === 0 || places.includes(undefined))
        return null;
    const text = JSON.stringify, group = text(`muda-eq-${sink}`);
    // A high shelf from 0 Hz moves everything: PipeWire's own way of a preamp
    const nodes = [`{ type = builtin name = pre label = bq_highshelf control = { Freq = 0 Q = 1.0 Gain = ${(-lowering(gains)).toFixed(2)} } }`,
        ...bands.map((f, i) => `{ type = builtin name = b${i} label = bq_peaking control = { Freq = ${f} Q = ${q} Gain = ${gains[i].toFixed(2)} } }`)];
    const names = ["pre", ...bands.map((f, i) => `b${i}`)];
    const links = names.slice(1).map((n, i) => `{ output = "${names[i]}:Out" input = "${n}:In" }`);
    return `context.properties = { log.level = 1 }
context.spa-libs = { audio.convert.* = audioconvert/libspa-audioconvert support.* = support/libspa-support }
context.modules = [
  { name = libpipewire-module-rt args = { } flags = [ ifexists nofail ] }
  { name = libpipewire-module-protocol-native }
  { name = libpipewire-module-client-node }
  { name = libpipewire-module-adapter }
  { name = libpipewire-module-filter-chain args = {
    node.description = "Equaliser" media.name = "Equaliser"
    filter.graph = {
      nodes = [ ${nodes.join("\n        ")} ]
      links = [ ${links.join("\n        ")} ]
    }
    audio.channels = ${places.length} audio.position = [ ${places.join(" ")} ]
    capture.props = {
      node.name = ${text(`muda-eq.${sink}`)} media.class = Audio/Sink node.link-group = ${group}
      filter.smart = true filter.smart.name = ${text(`muda-eq.${sink}`)} filter.smart.target = { node.name = ${text(sink)} }
      priority.session = 0 state.restore-props = false
    }
    playback.props = {
      node.name = ${text(`muda-eq-out.${sink}`)} node.passive = true node.link-group = ${group}
      stream.dont-remix = true state.restore-props = false
    }
  } }
]
`;
}
