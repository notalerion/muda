// SPDX-License-Identifier: GPL-3.0-or-later
// From: ../../services/Look.qml and ../../filetools/Look.qml before ticket 140, the names and values; the values are in the profile files now
// The look of the style in use, read from the key "look" of its profile file (docs/THEMES.md).
// Works without the shell: it reads the files itself. Whoever knows more sets name, mode, accent, greys and wallpaper.
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    property var frame: null
    readonly property var win: root.frame

    property var state: ({})
    property string statePath: Quickshell.env("MUDA_HYPR_PROFILE_STATE") || `${Quickshell.env("XDG_RUNTIME_DIR")}/hypr/${Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")}/muda-profile.json`
    property string schemePath: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/caelestia/scheme.json`
    property string shippedFolder: `${Quickshell.shellDir}/../../prototype/profiles`
    property string userFolder: Quickshell.env("MUDA_USER_DIR") || `${Quickshell.env("XDG_CONFIG_HOME") || `${Quickshell.env("HOME")}/.config`}/muda`

    property string name: String(root.state.name || "default")
    property string fallback: String(root.state.fallback || "")
    property string mode: root.state.look?.mode === "light" ? "light" : "dark"
    property string userAccent: String(root.state.look?.accent || "")
    property string greys: String(root.state.look?.ramp || "")
    property var wallpaper: null
    property bool wallpaperDark: true
    readonly property real clear: !root.highContrast && root.state.look?.blur === true ? Math.max(0, Math.min(90, Number(root.state.look.clear) || 0)) / 100 : 0

    property string drawnFor: root.face
    readonly property var plain: root.lookOf("default", [], true)
    readonly property var values: root.merge(root.plain, root.lookOf(root.name, [], false) ?? root.lookOf(root.fallback, [], false) ?? {})
    readonly property string face: ["windows", "nothing"].includes(root.values.face) ? root.values.face : "default"
    readonly property var shipped: root.merge(root.plain, root.lookOf(root.drawnFor, [], true) ?? {})
    readonly property bool ownGround: root.differs("base")
    readonly property bool ownTitle: root.values.ownTitle === true
    readonly property bool borders: root.highContrast || root.values.borders === true
    readonly property bool dots: root.values.dots === true
    readonly property string icons: String(root.values.icons ?? "")
    readonly property var shape: root.values.shape ?? {}

    // The speed of animations chosen in Settings (shell/daemons/Animations.qml): 0 none, 1 usual, more is calmer
    property string pacePath: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/caelestia/pace.json`
    property real pace: 1

    function time(ms: real): int {
        return Math.round(ms * root.pace);
    }

    property string contrastPath: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/muda/high-contrast.json`
    property bool highContrast: false
    readonly property var contrastSteps: ({ ground: ["#000000", "#ffffff"], raised: ["#262626", "#e6e6e6"], line: ["#767676", "#767676"], faint: ["#a6a6a6", "#595959"], dim: ["#e6e6e6", "#262626"], text: ["#ffffff", "#000000"] })
    readonly property var contrastRoles: ({
            base: "ground", content: "ground", card: "ground", sheet: "ground", tile: "ground", menu: "ground",
            control: "raised", cardHover: "raised", hover: "raised", pressed: "raised",
            cardLine: "line", stroke: "line", line: "line", dotOff: "line",
            off: "faint", quiet: "faint", dim: "dim", text: "text"
        })

    readonly property bool fromScheme: String(root.values.colours?.base?.[2] ?? "").startsWith("scheme.")
    readonly property bool dark: root.fromScheme && root.wallpaper ? root.wallpaperDark : root.mode !== "light"

    readonly property color base: root.colour("base")
    readonly property color content: root.colour("content")
    readonly property color card: root.colour("card")
    readonly property color cardLine: root.colour("cardLine")
    readonly property color cardHover: root.colour("cardHover")
    readonly property color sheet: root.colour("sheet")
    readonly property color tile: root.colour("tile")
    readonly property color control: root.colour("control")
    readonly property color stroke: root.colour("stroke")
    readonly property color line: root.colour("line")
    readonly property color menu: root.colour("menu")
    readonly property color text: root.colour("text")
    readonly property color dim: root.colour("dim")
    readonly property color off: root.colour("off")
    readonly property color quiet: root.colour("quiet")
    readonly property color hover: root.colour("hover")
    readonly property color pressed: root.colour("pressed")
    readonly property color accentColor: root.colour("accent")
    readonly property color accentInk: root.colour("accentInk")
    readonly property color mark: root.colour("mark")
    readonly property color bad: root.colour("bad")
    readonly property color good: root.colour("good")
    readonly property color dotOff: root.colour("dotOff")

    readonly property string font: root.family(textFile, "text") || "Noto Sans"
    readonly property string titleFont: root.family(titleFile, "titles") || root.font
    readonly property string dotFont: root.family(numberFile, "numbers") || root.font
    readonly property string labelFont: root.family(labelFile, "labels") || root.font
    readonly property string cardFont: root.family(cardFile, "cards") || root.font
    readonly property string monoFont: root.family(monoFile, "mono") || "monospace"

    readonly property var greyNames: ["bg", "surface", "raised", "border", "quiet", "muted", "fg"]
    readonly property var nearest: ({
            surfaceContainer: root.card, surfaceContainerHigh: root.tile, surfaceContainerHighest: root.control,
            primaryContainer: root.tinted(root.accentColor), secondaryContainer: root.tinted(root.accentColor), tertiaryContainer: root.tinted(root.mark), errorContainer: root.tinted(root.bad),
            onPrimaryContainer: root.text, onSecondaryContainer: root.text, onTertiaryContainer: root.text, onErrorContainer: root.text,
            inverseSurface: root.text, inverseOnSurface: root.base, onError: root.base, tertiary: root.mark
        })

    function tinted(tint: color): color {
        return Qt.tint(root.control, Qt.alpha(tint, 0.25));
    }

    function tone(role: string, night: string, day: string): color {
        const found = root.fromScheme && !root.highContrast ? root.wallpaper?.[role] : root.nearest[role];
        return found ?? (root.dark ? night : day);
    }

    function colour(role: string): color {
        const step = root.highContrast ? root.contrastSteps[root.contrastRoles[role]] : undefined;
        if (step)
            return step[root.dark ? 0 : 1];
        return root.colourIn(root.values, role);
    }

    function colourIn(values: var, role: string): color {
        const [dark, light, source] = [].concat(values.colours?.[role] ?? "#808080");
        return root.sourced(source ?? "") ?? (root.dark ? dark : light ?? dark);
    }

    function differs(role: string): bool {
        return !Qt.colorEqual(root.colourIn(root.shipped, role), root.colour(role));
    }

    function shades(table: var): var {
        return root.table(Object.entries(table).map(([name, [role, night, day]]) => [name, root.shade(role, night, day)]));
    }

    function shade(role: string, night: string, day: string): color {
        const usual = root.dark ? night : day;
        if (!["base", "text", role].some(r => root.differs(r)))
            return usual;
        const light = c => 0.299 * c.r + 0.587 * c.g + 0.114 * c.b;
        const ground = root.colourIn(root.shipped, "base"), from = Qt.tint(ground, root.colourIn(root.shipped, role));
        const span = light(root.colourIn(root.shipped, "text")) - light(from);
        const way = Math.abs(span) < 0.05 ? 0 : Math.max(-1, Math.min(1, (light(Qt.tint(ground, usual)) - light(from)) / span));
        const start = Qt.tint(root.base, root.colour(role));
        const moved = channel => Math.max(0, Math.min(1, start[channel] + way * (root.text[channel] - start[channel])));
        return Qt.rgba(moved("r"), moved("g"), moved("b"), 1);
    }

    function brightness(c: color): real {
        const linear = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b);
    }

    function contrast(a: color, b: color): real {
        const [low, high] = [root.brightness(a), root.brightness(b)].sort((x, y) => x - y);
        return (high + 0.05) / (low + 0.05);
    }

    function underText(colour: color, ground: color): color {
        const part = [1, 0.85, 0.7, 0.55, 0.4, 0.25].find(a => root.contrast(Qt.tint(ground, Qt.alpha(colour, a)), root.text) >= 4.5) ?? 0;
        return part === 1 ? colour : Qt.tint(ground, Qt.alpha(colour, part));
    }

    function sourced(source: string): var {
        const [, from, key, percent] = source.match(/^(\w+)(?:\.(\w+))?(?: (\d+)%)?$/) ?? [];
        const found = from === "accent" ? (key === "readable" ? root.readable(root.userAccent) : root.userAccent)
            : from === "greys" ? root.greys.split(" ")[root.greyNames.indexOf(key)]
            : from === "scheme" && root.fromScheme ? root.wallpaper?.[key] : undefined;
        return !found ? undefined : percent ? Qt.alpha(found, Number(percent) / 100) : found;
    }

    function readable(accent: string): var {
        if (accent === "")
            return undefined;
        const exact = root.values.accents?.[accent.toLowerCase()];
        if (exact)
            return exact[root.dark ? 0 : 1];
        const c = Qt.color(accent);
        return Qt.hsla(Math.max(0, c.hslHue), c.hslSaturation, root.dark ? Math.max(c.hslLightness, 0.65) : Math.min(c.hslLightness, 0.38), 1);
    }

    function family(file: FontFile, role: string): string {
        return file.path !== "" && file.status === FontLoader.Ready ? file.name : (root.values.fonts?.[role] ?? []).find(f => Qt.fontFamilies().includes(f)) ?? "";
    }

    function fontFile(role: string): string {
        return (root.values.fonts?.[role] ?? []).find(f => f.startsWith("file:")) ?? "";
    }

    function merge(under: var, over: var): var {
        const out = Object.assign({}, under, over);
        for (const group of ["colours", "accents", "fonts", "shape"])
            out[group] = Object.assign({}, under?.[group], over?.[group]);
        return out;
    }

    function lookOf(name: string, seen: var, shippedOnly: bool): var {
        if (!/^[a-zA-Z0-9_-]+$/.test(name))
            return null;
        for (const folder of shippedOnly ? [root.shippedFolder] : [root.userFolder, root.shippedFolder]) {
            const link = `${folder}/profiles/${name}.json`;
            const profile = seen.includes(link) ? null : root.read(link);
            if (!profile)
                continue;
            const above = root.lookOf(String(profile.extends ?? ""), [...seen, link], shippedOnly);
            return root.merge(above ?? {}, root.checked(profile.look, folder));
        }
        return null;
    }

    function read(path: string): var {
        const file = reader.createObject(root, { path: path }) as FileView;
        const text = file.text();
        file.destroy();
        try {
            const said = JSON.parse(text);
            return said && typeof said === "object" ? said : null;
        } catch (e) {
            return null;
        }
    }

    function table(pairs: var): var {
        const out = {};
        for (const [key, value] of pairs)
            out[key] = value;
        return out;
    }

    function checked(look: var, folder: string): var {
        const plain = group => look?.[group] && typeof look[group] === "object" ? Object.entries(look[group]) : [];
        const isColour = c => /^#([0-9a-f]{6}|[0-9a-f]{8})$/i.test(c);
        return Object.assign({}, look, {
            colours: root.table(plain("colours").map(([k, v]) => [k, [].concat(v)]).filter(([, v]) => v.slice(0, 2).every(isColour) && v.length > 0)),
            accents: root.table(plain("accents").filter(([, v]) => Array.isArray(v) && v.length === 2 && v.every(isColour))),
            fonts: root.table(plain("fonts").map(([k, v]) => [k, [].concat(v).map(f => String(f).includes("/") ? `file://${folder}/styles/${f}` : String(f))])),
            shape: root.table(plain("shape").filter(([, v]) => typeof v === "number"))
        });
    }

    visible: false

    Component {
        id: reader

        FileView {
            blockLoading: true
            printErrors: false
        }
    }

    component FontFile: FontLoader {
        property string path: ""

        onPathChanged: {
            if (path !== "")
                source = path;
        }
    }

    FontFile { id: textFile; path: root.fontFile("text") }
    FontFile { id: titleFile; path: root.fontFile("titles") }
    FontFile { id: numberFile; path: root.fontFile("numbers") }
    FontFile { id: labelFile; path: root.fontFile("labels") }
    FontFile { id: cardFile; path: root.fontFile("cards") }
    FontFile { id: monoFile; path: root.fontFile("mono") }

    FileView {
        path: root.statePath
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.state = JSON.parse(text()) ?? {};
            } catch (e) {}
        }
    }

    FileView {
        path: root.contrastPath
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.highContrast = JSON.parse(text()).on === true;
            } catch (e) {}
        }
    }

    FileView {
        path: root.pacePath
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const said = parseFloat(text());
            root.pace = said >= 0 ? said : 1;
        }
    }

    FileView {
        path: root.fromScheme ? root.schemePath : ""
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const said = JSON.parse(text());
                if (said.colours) {
                    root.wallpaperDark = said.mode !== "light";
                    root.wallpaper = root.table(Object.entries(said.colours).map(([role, hex]) => [role, `#${hex}`]));
                }
            } catch (e) {}
        }
    }
}
