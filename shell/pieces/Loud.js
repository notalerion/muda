// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at snapMode of Qt's Slider, which holds at every step and not at one place
.pragma library

const NEAR = 0.02;

function held(part, mark) {
    return mark < 1 && Math.abs(part - mark) < NEAR ? mark : part;
}
