// SPDX-License-Identifier: GPL-3.0-or-later
// The look in use: colours, corners and letters of windows, nothing or default. Only this file knows the styles.
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    property string style: "default"
    property bool dark: true
    property string wish: ""
    property real clear: 0 // of the window's own colour, when the style blurs behind windows
    readonly property bool windows: root.style === "windows"
    readonly property bool nothing: root.style === "nothing"

    readonly property color seed: root.wish !== "" ? root.wish : root.nothing ? "#d71921" : root.windows ? "#0078d4" : "#80d5cb"
    // default: the whole palette grows out of one colour, as in Caelestia
    function tone(light: real, much: real): color {
        return Qt.hsla(Math.max(0, root.seed.hslHue), much, light, 1);
    }
    function pick(windows: color, windowsLight: color, nothing: color, nothingLight: color, other: color, otherLight: color): color {
        return root.windows ? (root.dark ? windows : windowsLight) : root.nothing ? (root.dark ? nothing : nothingLight) : (root.dark ? other : otherLight);
    }

    readonly property color base: pick("#202020", "#f3f3f3", "#000000", "#f5f5f5", tone(0.055, 0.25), tone(0.97, 0.3))
    readonly property color card: pick("#2b2b2b", "#fbfbfb", "#0e0e0e", "#ffffff", tone(0.1, 0.2), tone(0.93, 0.3))
    readonly property color field: pick("#2d2d2d", "#ffffff", "#1a1a1a", "#f1f1f1", tone(0.14, 0.2), tone(0.89, 0.3))
    readonly property color hover: pick("#383838", "#f0f0f0", "#242424", "#e4e4e4", tone(0.2, 0.2), tone(0.84, 0.3))
    readonly property color line: pick("#3d3d3d", "#dcdcdc", "#2a2a2a", "#d9d9d9", tone(0.2, 0.15), tone(0.8, 0.2))
    readonly property color text: pick("#ffffff", "#1a1a1a", "#f2f2f2", "#0b0b0b", tone(0.92, 0.12), tone(0.1, 0.2))
    readonly property color dim: pick("#c5c5c5", "#5f5f5f", "#8c8c8c", "#6e6e6e", tone(0.72, 0.1), tone(0.35, 0.1))
    readonly property color main: root.nothing ? root.text : root.windows ? (root.wish === "" ? (root.dark ? "#4cc2ff" : "#0067c0") : tone(root.dark ? 0.65 : 0.38, root.seed.hslSaturation)) : tone(root.dark ? 0.72 : 0.32, 0.45)
    readonly property color ink: root.nothing ? root.base : root.dark ? "#000000" : "#ffffff"
    readonly property color point: root.nothing ? "#d71921" : root.main
    readonly property color bad: root.nothing ? "#d71921" : root.dark ? "#ff99a4" : "#c42b1c"

    readonly property int corner: root.windows ? 4 : root.nothing ? 18 : 16
    readonly property int cardCorner: root.windows ? 8 : root.nothing ? 24 : 24
    readonly property int control: root.windows ? 32 : 38
    readonly property int size: root.windows ? 13 : 14
    readonly property int edge: root.windows ? 20 : 26
    readonly property bool lined: root.windows

    readonly property string letters: root.nothing ? (grotesk.status === FontLoader.Ready ? grotesk.name : "Noto Sans")
        : root.windows ? (Qt.fontFamilies().includes("Selawik") ? "Selawik" : "Noto Sans") : (Qt.fontFamilies().includes("Rubik") ? "Rubik" : "Noto Sans")
    readonly property string labels: root.nothing && mono.status === FontLoader.Ready ? mono.name : root.letters
    readonly property string titles: root.nothing && dots.status === FontLoader.Ready ? dots.name : root.letters

    // The letters of Nothing lie in its style; without them the plain ones do
    readonly property string fonts: `file://${Quickshell.shellDir}/../../prototype/profiles/styles/nothing/fonts/`
    property FontLoader dots: FontLoader { source: root.nothing ? `${root.fonts}Doto[ROND,wght].ttf` : "" }
    property FontLoader mono: FontLoader { source: root.nothing ? `${root.fonts}SpaceMono-Regular.ttf` : "" }
    property FontLoader grotesk: FontLoader { source: root.nothing ? `${root.fonts}SpaceGrotesk-Regular.otf` : "" }

    property FileView state: FileView {
        path: Quickshell.env("MUDA_HYPR_PROFILE_STATE") || `${Quickshell.env("XDG_RUNTIME_DIR")}/hypr/${Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")}/muda-profile.json`
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const said = JSON.parse(text());
                const names = [said.name, said.fallback].map(n => String(n ?? ""));
                root.style = names.some(n => n.startsWith("windows")) ? "windows" : names.some(n => n.startsWith("nothing")) ? "nothing" : "default";
                root.dark = said.look?.mode !== "light";
                root.wish = said.look?.accent ?? "";
                root.clear = root.windows && said.look?.blur === true ? Math.max(0, Math.min(90, Number(said.look.clear) || 0)) / 100 : 0;
            } catch (e) {}
        }
    }
}
