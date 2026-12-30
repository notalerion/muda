pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import Caelestia.Scheme
import qs.utils

// The accent colour of every style, one stored value each. A style without one has the colour it ships with.
// "default" is Caelestia's own look: there the colour is what its palette is made from.
QtObject {
    id: root

    property string profile: "" // the active one, "" for Caelestia's own look
    property string mode: "dark"
    property string shipped: "" // accent the active style ships with

    readonly property string style: root.profile || "default"
    readonly property bool generated: root.style === "default"
    readonly property var entry: root.stored[root.style] ?? ({})

    readonly property string value: root.entry.accent || root.shipped
    readonly property bool changed: Boolean(root.entry.accent)
    // From the wallpaper: a choice in every style, the shipped one in the default look
    readonly property bool automatic: root.generated ? !root.changed : root.entry.automatic === true
    readonly property var recent: root.entry.recent ?? []
    readonly property string scheme: String(root.entry.scheme ?? "")
    readonly property bool onBars: root.entry.bars === true
    readonly property bool onFrames: root.entry.frames === true
    // How far the greys of surfaces go towards the accent, 0 (as shipped) to 100
    // Off: the colour is an accent only and the greys stay grey
    readonly property bool onSurfaces: !root.generated && root.entry.surfaces === true
    readonly property int tint: root.onSurfaces ? Math.max(0, Math.min(100, Math.round(Number(root.entry.tint) || 0))) : 0
    // The same colours for other programs too (GTK, Qt, the terminal)
    readonly property bool programs: root.entry.programs !== false

    // How windows and panels are drawn beyond colours; the windows style has it.
    // blur: see the desktop through them, `clear` percent; panels: Start and the like too; fade: percent for other programs
    readonly property var glassUsual: ({ blur: false, clear: 45, softness: "normal", panels: true, fade: 0, corners: "round", border: true, shadow: true })
    readonly property var glassRanges: ({ clear: [0, 90], fade: [0, 40] })
    readonly property var glassChoices: ({ softness: ["light", "normal", "strong"], corners: ["round", "small", "square"] })
    readonly property var glass: root.glassOf(root.entry)

    function glassOf(entry: var): var {
        const out = {};
        for (const key in root.glassUsual) {
            const usual = root.glassUsual[key], value = entry?.glass?.[key], range = root.glassRanges[key];
            const fits = typeof value === typeof usual && (!range || value >= range[0] && value <= range[1]) && (!root.glassChoices[key] || root.glassChoices[key].includes(value));
            out[key] = fits ? value : usual;
        }
        return out;
    }

    function setGlass(key: string, value: var): void {
        if (key in root.glassUsual && root.glassOf({ glass: { [key]: value } })[key] === value)
            root.change({ glass: Object.assign({}, root.entry.glass, { [key]: value }) });
    }

    function resetGlass(): void {
        root.change({ glass: {} });
    }

    // The strongest of the wallpaper's main colours, not too dark and not too light to be an accent
    readonly property string fromWallpaper: {
        let best = null;
        for (const colour of [...Wallpapers.colours].slice(0, 4)) {
            if (best === null || colour.hslSaturation > best.hslSaturation + 0.15)
                best = colour;
        }
        if (best === null)
            return "";
        return Qt.hsla(Math.max(0, best.hslHue), best.hslSaturation, Math.max(0.32, Math.min(0.6, best.hslLightness)), 1).toString();
    }

    // { style: { accent, automatic, recent, bars, frames, surfaces, tint, programs, scheme, ramps, before } }
    // Read when first asked for: the style takes its colours before this service is completed
    property var stored: root.read()

    function read(): var {
        try {
            const parsed = JSON.parse(root.store.text() || "{}");
            if (parsed && typeof parsed === "object" && !Array.isArray(parsed))
                return parsed;
        } catch (e) {
            console.warn("[profiles] accents.json cannot be read:", e);
        }
        return {};
    }

    signal edited
    // Shown at once, not written: a slider that is still being moved
    signal previewed

    function pick(colour: string): void {
        const hex = String(colour).toLowerCase();
        if (!/^#[0-9a-f]{6}$/.test(hex))
            return;
        const next = {
            accent: hex,
            automatic: false,
            recent: [hex, ...root.recent.filter(c => c !== hex)].slice(0, 6)
        };
        if (root.generated && !root.changed)
            next.before = [Colours.scheme, Colours.flavour];
        root.change(next);
    }

    function setAutomatic(on: bool): void {
        if (root.generated || !on)
            root.change({ accent: on ? "" : root.value, automatic: false });
        else
            root.change({ accent: root.fromWallpaper || root.value, automatic: true });
    }

    function setOnBars(on: bool): void {
        root.change({ bars: on });
    }

    function setOnFrames(on: bool): void {
        root.change({ frames: on });
    }

    function previewTint(amount: real): void {
        root.stored = Object.assign({}, root.stored, {
            [root.style]: Object.assign({}, root.entry, { tint: Math.round(amount), surfaces: true })
        });
        root.previewed();
    }

    function setTint(amount: real): void {
        root.change({ tint: Math.round(amount), surfaces: true });
    }

    function setOnSurfaces(on: bool): void {
        root.change({ surfaces: on, tint: Number(root.entry.tint) || 40 });
    }

    function setPrograms(on: bool): void {
        root.change({ programs: on });
    }

    readonly property var rampTokens: ["bg", "surface", "raised", "border", "quiet", "muted", "fg"]

    // The greys of a ready palette by rampTokens, "" without one: for windows outside the shell
    readonly property string ramp: root.rampOf(root.entry).join(" ")

    function rampOf(entry: var): var {
        const ramp = entry?.ramps?.[root.mode];
        const whole = Array.isArray(ramp) && ramp.length === root.rampTokens.length && ramp.every(c => /^#[0-9a-f]{6}$/.test(c));
        return whole ? ramp : [];
    }

    // A ready palette. ramps: { dark, light }, each the greys named in rampTokens, or without the one it has not
    function setScheme(id: string, colour: string, ramps: var): void {
        root.change({ scheme: id, ramps: ramps, accent: colour, automatic: false, tint: 0, surfaces: false });
    }

    // A ready set: the accent, and its tint for when surfaces are coloured
    function preset(colour: string, amount: int): void {
        root.change({ accent: colour, automatic: false, tint: amount });
    }

    // The colour the style ships with; the recent ones stay
    function reset(): void {
        root.change({ accent: "", automatic: false, tint: 0, surfaces: false, scheme: "", ramps: {} });
    }

    function change(part: var): void {
        const before = root.entry.before;
        root.stored = Object.assign({}, root.stored, {
            [root.style]: Object.assign({}, root.entry, part)
        });
        root.store.setText(JSON.stringify(root.stored, null, 2));
        root.seed(before);
        root.edited();
    }

    // What the user chose for a style, to put over the tokens of its profile
    function tokensFor(name: string): var {
        const own = root.stored[name] ?? ({});
        const out = ({});
        if (own.accent)
            out.accent = own.accent;
        if (own.bars === true)
            out.accentBars = true;
        if (own.frames === true)
            out.accentFrames = true;
        if (own.surfaces === true && Number(own.tint) > 0)
            out.tint = Number(own.tint);
        root.rampOf(own).forEach((colour, i) => out[root.rampTokens[i]] = colour);
        if (own.glass)
            out.glass = root.glassOf(own);
        return out;
    }

    function seed(before: var): void {
        if (typeof Colours.setSeed !== "function")
            return;
        const own = root.stored["default"]?.accent ?? "";
        if (own !== "")
            Colours.setSeed(own);
        else
            Colours.clearSeed(before?.[0] ?? "", before?.[1] ?? "");
    }

    onFromWallpaperChanged: {
        if (!root.generated && root.automatic && root.fromWallpaper !== "" && root.fromWallpaper !== root.entry.accent)
            root.change({ accent: root.fromWallpaper });
    }

    readonly property FileView store: FileView {
        path: `${Paths.state}/accents.json`
        blockLoading: true
        atomicWrites: true
        printErrors: false
    }

    Component.onCompleted: root.seed(null)
}
