// SPDX-License-Identifier: GPL-3.0-or-later
// The way of a panel in and out, with the times and curves of this style
import qs.pieces

PanelWay {
    enterTime: Motion.panelIn
    exitTime: Motion.panelOut
    fadeTime: Motion.fade
    enterCurve: Motion.enter
    exitCurve: Motion.exit
    fadeOnly: Motion.off
}
