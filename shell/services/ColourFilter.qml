// SPDX-License-Identifier: GPL-3.0-or-later
// The colour filter as panels and pages see it; hypr/hyprland/colour_filter.lua does the work and reads the same file at login.
// From: ScreenKeys.qml
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import qs.utils

Singleton {
    id: root

    readonly property bool on: Boolean(kept.values.on)
    readonly property string kind: kept.values.kind
    readonly property int strength: kept.values.strength
    readonly property var chosen: root.all.find(filter => filter.id === root.kind) ?? null
    readonly property var words: ({
            deutan: Tr.tr("Red-green, weak green"),
            protan: Tr.tr("Red-green, weak red"),
            tritan: Tr.tr("Blue-yellow"),
            grey: Tr.tr("Greyscale"),
            "grey-turned": Tr.tr("Greyscale, inverted"),
            turned: Tr.tr("Inverted")
        })
    // [{ id, text, strong, light, matrix, add }], empty until a page asks (load())
    property var all: []

    function load(): void {
        if (root.all.length > 0)
            return;
        const numbers = JSON.parse(file.text() || "{}").filters ?? [];
        root.all = numbers.map(filter => Object.assign({ text: root.words[filter.id] }, filter));
    }

    function setOn(on: bool): void {
        root.change({ on: on });
    }

    function pick(kind: string): void {
        root.change({ on: true, kind: kind });
    }

    function setStrength(percent: real): void {
        const next = Math.round(Math.max(10, Math.min(100, percent)) / 10) * 10;
        if (next !== root.strength)
            root.change({ strength: next });
    }

    function change(part: var): void {
        kept.change(part);
        Hypr.extras.message(`eval require("hyprland.colour_filter").set(${root.on}, ${Hypr.luaString(root.kind)}, ${root.strength})`);
    }

    function toLight(c: real): real {
        return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
    }

    function fromLight(c: real): real {
        return c <= 0.0031308 ? c * 12.92 : 1.055 * Math.pow(c, 1 / 2.4) - 0.055;
    }

    // How a colour looks through a filter; the one that is on already lies over the whole screen
    function through(colour: color, filter: var): color {
        if (root.on && filter.id === root.kind)
            return colour;
        const part = filter.strong ? root.strength / 100 : 1;
        const from = [colour.r, colour.g, colour.b].map(c => filter.light ? root.toLight(c) : c);
        const [r, g, b] = filter.matrix.map((row, i) => {
            const turned = row.reduce((sum, share, k) => sum + share * from[k], filter.add);
            const mixed = Math.max(0, Math.min(1, from[i] + (turned - from[i]) * part));
            return filter.light ? root.fromLight(mixed) : mixed;
        });
        return Qt.rgba(r, g, b, 1);
    }

    Kept {
        id: kept

        name: "colour-filter"
        standards: ({ on: false, kind: "grey", strength: 100 })
    }

    FileView {
        id: file

        path: `${Paths.modules}/../hypr/hyprland/colour_filters.json`
        preload: false
        blockLoading: true
        printErrors: false
    }
}
