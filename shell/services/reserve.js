// SPDX-License-Identifier: GPL-3.0-or-later
// The arithmetic of the backup power, without a clock or a battery of its own (Reserve.qml has them)
.pragma library

// Here the computer is switched off, in percent of the battery. UPower itself acts at 2, a bit lower
var END = 2.2;
var MINUTES = 20;
// Watts of a laptop that does the least, until this one has been measured
var USUAL = 10;

// An old battery loses more than it says it gives. Until that is measured: below 80 % of its first capacity
// (design, 0: not known) it is taken to lose as much more as it has shrunk, up to half
function loss(capacity, design) {
    return capacity > 0 && design > 0 && capacity < design * 0.8 ? Math.min(1.5, design * 0.8 / capacity) : 1;
}

// Percent kept back: 20 minutes with the capacity (Wh) of today
function held(watts, capacity, design) {
    if (!(capacity > 0))
        return 8;
    return Math.max(5, Math.min(12, Math.round(END + 100 * (watts > 0 ? watts : USUAL * loss(capacity, design)) * MINUTES / 60 / capacity)));
}

function shown(real, held) {
    return Math.max(0, Math.min(100, (real - held) * 100 / (100 - held)));
}

// What the kernel says about the batteries, added up: Wh, W, and volts per cell (0: not known)
function read(text) {
    var out = { energy: 0, full: 0, design: 0, power: 0, cell: 0, discharging: /^POWER_SUPPLY_STATUS=Discharging$/m.test(text) };
    text.split(/^(?=DEVTYPE=|POWER_SUPPLY_NAME=)/m).forEach(function (part) {
        var v = {};
        part.split("\n").forEach(function (line) {
            var m = /^POWER_SUPPLY_(\w+)=(-?\d+)$/.exec(line);
            if (m)
                v[m[1]] = Number(m[2]) / 1e6;
        });
        var design = v.VOLTAGE_MIN_DESIGN || v.VOLTAGE_NOW || 0;
        if (v.ENERGY_NOW !== undefined && v.ENERGY_FULL > 0) {
            out.energy += v.ENERGY_NOW;
            out.full += v.ENERGY_FULL;
            out.design += v.ENERGY_FULL_DESIGN || v.ENERGY_FULL;
        } else if (v.CHARGE_NOW !== undefined && v.CHARGE_FULL > 0) {
            out.energy += v.CHARGE_NOW * design;
            out.full += v.CHARGE_FULL * design;
            out.design += (v.CHARGE_FULL_DESIGN || v.CHARGE_FULL) * design;
        } else {
            return;
        }
        out.power += Math.abs(v.POWER_NOW !== undefined ? v.POWER_NOW : (v.CURRENT_NOW || 0) * (v.VOLTAGE_NOW || design));
        // The design voltage is 3.6 to 3.87 V for each cell in a row
        var cells = Math.round(design / 3.7);
        var cell = cells > 0 ? (v.VOLTAGE_NOW || 0) / cells : 0;
        // The strongest counts: with two batteries the computer goes on with the other one
        if (cell > 2 && cell < 5)
            out.cell = Math.max(out.cell, cell);
    });
    return out;
}

// --- Time left. One estimate lives from the start of the backup power to its end

// watts: what was measured the last time, with the loss in it; 0: never
function begin(now, watts, loss) {
    return { start: now, known: watts > 0 ? watts : 0, watts: watts > 0 ? watts / loss : 0, loss: loss, sure: false, last: now, seen: [], seconds: -1, above: 0 };
}

// now in ms; answers the seconds to show. They may fall as they like and rise slowly
function step(est, now, energy, full, power) {
    var age = (now - est.start) / 1000;
    var gap = Math.max(0, now - est.last) / 1000;
    est.last = now;
    // The first ten seconds are still those of the computer at full speed; then it learns fast, later calmly
    if (est.watts <= 0)
        est.watts = Math.max(USUAL, power * 0.85); // rather too little time than too much
    else if (age >= 10 && power > 0)
        est.watts += (power - est.watts) * (1 - Math.exp(-gap / (age < 60 ? 12 : 45)));
    // What the battery says it gives, until its loss is seen in its charge
    var use = age < 10 && est.known > 0 ? est.known : est.watts * (est.sure ? 1 : est.loss);
    if (age >= 10 && (est.seen.length === 0 || energy !== est.seen[est.seen.length - 1][1]))
        est.seen.push([now, energy]);
    while (est.seen.length > 1 && now - est.seen[0][0] > 240000)
        est.seen.shift();
    if (est.seen.length > 4) {
        var newest = est.seen[est.seen.length - 1];
        var span = (newest[0] - est.seen[0][0]) / 3600000;
        var lost = (est.seen[0][1] - newest[1]) / span;
        if (span >= 0.03) {
            est.sure = true;
            // A little more is only noise in a healthy one
            use = lost > est.watts * (est.loss > 1 ? 1 : 1.15) ? lost : est.watts;
        }
    }
    var left = Math.max(0, (energy - full * END / 100) * 3600 / use);
    if (est.seconds < 0 || left <= est.seconds) {
        est.seconds = left;
        est.above = 0;
    } else if (left > est.seconds + Math.max(60, est.seconds * 0.1)) {
        est.above += gap;
        if (est.above >= 60) {
            est.seconds += 60;
            est.above = 0;
        }
    } else {
        est.above = 0;
    }
    return est.seconds;
}

// Whole minutes, below three in halves
function round(seconds) {
    return seconds >= 180 ? Math.floor(seconds / 60) * 60 : Math.floor(seconds / 30) * 30;
}
