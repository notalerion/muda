// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma Singleton

import QtQuick
import Quickshell
import "Tint.js" as Tint

Singleton {
    id: root

    property var tokens: null
    property var services: null
    property var bus: null

    function sync(nextTokens, nextServices, nextBus) {
        if (nextTokens !== undefined)
            root.tokens = nextTokens;
        if (nextServices !== undefined) {
            root.services = nextServices;
            WIcons.services = nextServices;
        }
        if (nextBus !== undefined)
            root.bus = nextBus;
    }

    // When the shell ends the services go first: all that reads them here would write an error
    Connections {
        target: root.services
        ignoreUnknownSignals: true

        function onEnding(): void {
            root.sync(null, null, null);
        }
    }

    property string iconsPath: Qt.resolvedUrl("icons").toString().replace(/\/$/, "")
    property bool dark: {
        const m = (root.tokens?.plain ? root.tokens.mode : undefined) ?? root.services?.profile?.mode ?? root.tokens?.mode ?? "dark";
        return m !== "light";
    }
    readonly property color accentBase: root.tokens?.accent ?? "#0078D4"
    // "Tint of windows and panels": how far the greys below go towards the accent, 0 to 100
    readonly property real tint: Number(root.tokens?.tint ?? 0)
    function tinted(grey) {
        return Tint.tinted(grey, root.accentBase, root.tint);
    }
    // Windows shows a lighter shade of the accent on dark and a darker one on light
    property color accentColor: {
        if (Qt.colorEqual(root.accentBase, "#0078D4"))
            return root.dark ? "#4CC2FF" : "#0067C0";
        const c = root.accentBase;
        return Qt.hsla(c.hslHue, c.hslSaturation, root.dark ? Math.max(c.hslLightness, 0.65) : Math.min(c.hslLightness, 0.38), 1);
    }
    // "Show accent color on Start and taskbar": Windows allows it in dark mode only. Dark enough for white text
    readonly property bool accentBars: root.dark && root.tokens?.accentBars === true
    readonly property color accentBase0: Qt.hsla(Math.max(0, root.accentBase.hslHue), root.accentBase.hslSaturation, Math.min(root.accentBase.hslLightness, 0.24), 1)
    readonly property color accentBase1: Qt.hsla(Math.max(0, root.accentBase.hslHue), root.accentBase.hslSaturation, Math.min(root.accentBase.hslLightness, 0.28), 1)
    property bool transparencyEnabled: root.tokens?.transparency !== undefined ? Boolean(root.tokens.transparency) : true
    readonly property bool batterySaver: Boolean(root.tokens?.batterySaver)
        || (root.services?.power?.hasBattery === true && (root.services.power.saver || String(root.services.power.profile ?? "") === "power-saver"))
    readonly property bool effectiveTransparency: root.transparencyEnabled && !root.batterySaver
        && Boolean(root.services?.system?.transparencyEffects ?? true)

    // "Blur" in Personalization > Colors: 0 when off, else how much of the desktop comes through
    readonly property var ownGlass: root.tokens?.glass ?? null
    readonly property real windowClear: root.ownGlass?.blur === true && root.effectiveTransparency ? root.ownGlass.clear / 100 : 0
    // The compositor blurs behind panels only where they are more than half there (ignore_alpha in windows.lua)
    readonly property real panelClear: root.ownGlass?.panels === true ? Math.min(0.46, root.windowClear) : 0

    // Light acrylic takes the hue of the wallpaper; without this it is a dull grey
    readonly property string wallpaperPath: String(root.services?.wallpaper?.currentStill ?? root.services?.wallpaper?.current ?? "").replace(/^file:\/\//, "")
    readonly property ColorQuantizer wallpaperColour: ColorQuantizer {
        source: !root.dark && root.effectiveTransparency && root.wallpaperPath !== "" ? Qt.resolvedUrl(`file://${root.wallpaperPath}`) : ""
        depth: 0
        rescaleSize: 64
    }
    function glass(grey) {
        return root.tinted(Tint.glass(grey, !root.dark && root.effectiveTransparency ? root.wallpaperColour.colors[0] ?? null : null));
    }

    // Calibrated with Hyprland Dual-Kawase blur (hypr/profiles/windows.lua) against
    // WinUI 3 Acrylic (microsoft/microsoft-ui-xaml, MIT): frosted tint with >= 4.5:1
    // text contrast over white (dark) and black (light); exact solid fallback when off.
    property real backgroundTransparency: root.effectiveTransparency ? Math.max(root.panelClear, root.dark ? 0.20 : 0.12) : 0
    property real panelBackgroundTransparency: root.effectiveTransparency ? Math.max(root.panelClear, root.dark ? 0.16 : 0.08) : 0
    property real panelLayerTransparency: root.dark ? 0.9 : 0.7
    property real contentTransparency: root.dark ? 0.87 : 0.5

    function applyBackgroundTransparency(col) {
        return ColorUtils.applyAlpha(col, 1 - root.backgroundTransparency);
    }

    function applyContentTransparency(col) {
        return ColorUtils.applyAlpha(col, 1 - root.contentTransparency);
    }

    readonly property var lightColors: QtObject {
        id: lightPalette

        property color bgPanelBody: root.glass("#F2F2F2")
        property color bgPanelSeparator: root.tinted("#E0E0E0")
        property color bg0: root.glass("#F3F3F3")
        property color bg1Base: root.glass("#F9F9F9")
        property color bg1: root.glass("#F9F9F9")
        property color bg1Hover: root.glass("#F7F7F7")
        property color bg1Active: root.tinted("#EFEFEF")
        property color bg1Border: root.tinted("#E9E9E9")
        property color bg2: root.glass("#FBFBFB")
        property color bg2Base: root.glass("#FBFBFB")
        property color bg2Hover: root.glass("#FFFFFF")
        property color bg2Active: root.tinted("#EEEEEE")
        property color bg2Border: root.tinted("#E0E0E0")
        property color subfg: "#5C5C5C"
        property color fg: "#1B1B1B"
        property color fg1: "#626262"
        property color inactiveIcon: root.tinted("#C4C4C4")
        property color controlBgInactive: root.tinted("#555458")
        property color controlBg: root.tinted("#807F85")
        property color controlBgHover: root.tinted("#57575B")
        property color controlFg: "#FFFFFF"
        property color accentUnfocused: "#72000000"
        property color link: "#235CCF"
        property color inputBg: ColorUtils.transparentize(lightPalette.bg0, 0.4)
    }

    readonly property var darkColors: QtObject {
        id: darkPalette

        property color bgPanelBody: root.tinted("#242424")
        property color bgPanelSeparator: root.tinted("#191919")
        property color bg0: root.tinted("#202020")
        property color bg1Base: root.tinted("#2C2C2C")
        property color bg1: root.tinted("#2C2C2C")
        property color bg1Hover: root.tinted("#292929")
        property color bg1Active: root.tinted("#252525")
        property color bg1Border: root.tinted("#BEBEBE")
        property color bg2Base: root.tinted("#313131")
        property color bg2: root.tinted("#313131")
        property color bg2Hover: root.tinted("#363636")
        property color bg2Active: root.tinted("#2B2B2B")
        property color bg2Border: root.tinted("#404040")
        property color subfg: "#CED1D7"
        property color fg: "#FFFFFF"
        property color fg1: "#D1D1D1"
        property color inactiveIcon: root.tinted("#494949")
        property color controlBgInactive: root.tinted("#CDCECF")
        property color controlBg: root.tinted("#9B9B9B")
        property color controlBgHover: root.tinted("#CFCED1")
        property color controlFg: "#454545"
        property color accentUnfocused: "#8BFFFFFF"
        property color link: "#A7C9FC"
        property color inputBg: ColorUtils.transparentize(darkPalette.bg0, 0.5)
    }

    readonly property var colors: QtObject {
        id: activeColors

        property color shadow: ColorUtils.transparentize("#161616", 0.62)
        property color ambientShadow: ColorUtils.transparentize("#000000", 0.75)
        // Exact WinUI 3 "Without blur" fallbacks when transparency is off or battery saver is active
        property color bgPanelFooterBase: root.accentBars ? root.accentBase0 : root.effectiveTransparency
            ? (root.dark ? darkPalette.bg0 : lightPalette.bg0)
            : root.tinted(root.dark ? "#1C1C1C" : "#EEEEEE")
        property color bgPanelFooterBackground: ColorUtils.transparentize(activeColors.bgPanelFooterBase, root.panelBackgroundTransparency)
        property color bgPanelFooter: ColorUtils.transparentize(activeColors.bgPanelFooterBackground, root.panelLayerTransparency)
        property color bgPanelBodyBase: root.accentBars ? root.accentBase1 : root.effectiveTransparency
            ? (root.dark ? darkPalette.bgPanelBody : lightPalette.bgPanelBody)
            : root.tinted(root.dark ? "#2C2C2C" : "#F9F9F9")
        property color bgPanelBody: root.effectiveTransparency
            ? ColorUtils.solveOverlayColor(activeColors.bgPanelFooterBackground, activeColors.bgPanelBodyBase, 1 - root.panelLayerTransparency)
            : activeColors.bgPanelBodyBase
        property color bgPanelSeparator: ColorUtils.solveOverlayColor(activeColors.bgPanelBodyBase, root.dark ? darkPalette.bgPanelSeparator : lightPalette.bgPanelSeparator, 1 - root.panelBackgroundTransparency)

        property color bg0Base: root.accentBars ? root.accentBase0 : root.effectiveTransparency
            ? (root.dark ? darkPalette.bg0 : lightPalette.bg0)
            : root.tinted(root.dark ? "#1C1C1C" : "#EEEEEE")
        property color bg0: ColorUtils.transparentize(activeColors.bg0Base, root.backgroundTransparency)
        property color bg0Border: root.tinted("#66757575")
        property color micaBaseFallback: root.tinted(root.dark ? "#202020" : "#F3F3F3")
        property color micaAltFallback: root.tinted(root.dark ? "#202020" : "#E8E8E8")

        property color bg1Base: root.dark ? darkPalette.bg1 : lightPalette.bg1
        property color bg1: ColorUtils.solveOverlayColor(activeColors.bg0Base, activeColors.bg1Base, 1 - root.contentTransparency)
        property color bg1Hover: ColorUtils.solveOverlayColor(activeColors.bg0Base, root.dark ? darkPalette.bg1Hover : lightPalette.bg1Hover, 1 - root.contentTransparency)
        property color bg1Active: ColorUtils.solveOverlayColor(activeColors.bg0Base, root.dark ? darkPalette.bg1Active : lightPalette.bg1Active, 1 - root.contentTransparency)
        property color bg1Border: ColorUtils.solveOverlayColor(activeColors.bg0Base, root.dark ? darkPalette.bg1Border : lightPalette.bg1Border, 1 - root.contentTransparency)

        property color bg2Base: root.dark ? darkPalette.bg2 : lightPalette.bg2
        property color bg2: ColorUtils.solveOverlayColor(activeColors.bgPanelBodyBase, activeColors.bg2Base, 1 - root.contentTransparency)
        property color bg2Hover: ColorUtils.solveOverlayColor(activeColors.bgPanelBodyBase, root.dark ? darkPalette.bg2Hover : lightPalette.bg2Hover, 1 - root.contentTransparency)
        property color bg2Active: ColorUtils.solveOverlayColor(activeColors.bgPanelBodyBase, root.dark ? darkPalette.bg2Active : lightPalette.bg2Active, 1 - root.contentTransparency)
        property color bg2Border: ColorUtils.solveOverlayColor(activeColors.bgPanelBodyBase, root.dark ? darkPalette.bg2Border : lightPalette.bg2Border, 1 - root.contentTransparency)

        property color subfg: root.dark ? darkPalette.subfg : lightPalette.subfg
        property color fg: root.dark ? darkPalette.fg : lightPalette.fg
        property color fg1: root.dark ? darkPalette.fg1 : lightPalette.fg1
        property color inactiveIcon: root.dark ? darkPalette.inactiveIcon : lightPalette.inactiveIcon
        property color link: root.dark ? darkPalette.link : lightPalette.link

        property color controlBgInactive: root.dark ? darkPalette.controlBgInactive : lightPalette.controlBgInactive
        property color controlBg: root.dark ? darkPalette.controlBg : lightPalette.controlBg
        property color controlBgHover: root.dark ? darkPalette.controlBgHover : lightPalette.controlBgHover
        property color controlFg: root.dark ? darkPalette.controlFg : lightPalette.controlFg
        property color inputBg: root.dark ? darkPalette.inputBg : lightPalette.inputBg
        property color danger: "#C42B1C"
        property color dangerActive: "#B62D1F"
        property color warning: "#FF9900"

        property color accent: root.accentColor
        property color accentHover: ColorUtils.mix(root.accentColor, root.dark ? "#000000" : "#FFFFFF", 0.9) // WinUI: the accent at 90 % and 80 %
        property color accentActive: ColorUtils.mix(root.accentColor, root.dark ? "#000000" : "#FFFFFF", 0.8)
        property color accentText: root.dark ? Qt.lighter(root.accentColor, 1.3) : Qt.darker(root.accentColor, 1.3)
        // Taskbar buttons: hover and open, pressed, outline
        property color barButton: root.dark ? "#0FFFFFFF" : "#80FFFFFF"
        property color barButtonActive: root.dark ? "#0AFFFFFF" : "#4DFFFFFF"
        property color barButtonBorder: root.dark ? "#18FFFFFF" : "#0F000000"
        property color accentUnfocused: root.dark ? darkPalette.accentUnfocused : lightPalette.accentUnfocused
        property color accentFg: Tint.textOn(activeColors.accent)
        property color selection: ColorUtils.applyAlpha(root.accentColor, 0.35)
        property color selectionFg: root.dark ? "#FFFFFF" : "#000000"
    }

    readonly property var radius: QtObject {
        property int none: 0
        property int small: 2
        property int medium: 4
        property int large: 8
        property int xLarge: 12
    }

    readonly property var font: QtObject {
        readonly property var family: QtObject {
            // By itself: every part of the style sets the tokens, and the list of all fonts takes 2 ms each time
            readonly property string wanted: String(root.tokens?.fontFamily ?? "Selawik")
            property string ui: Qt.fontFamilies().includes(wanted) ? wanted : "Noto Sans"
        }
        readonly property var weight: QtObject {
            property int thin: Font.Normal
            property int regular: Font.Normal
            property int strong: Font.DemiBold
            property int stronger: Math.round((Font.DemiBold + 2 * Font.Bold) / 3)
            property int strongest: Font.Bold
        }
        readonly property var pixelSize: QtObject {
            property real normal: 12
            property real large: 14
            property real larger: 15
            property real xlarger: 17
        }
        readonly property var variableAxes: QtObject {
            property var ui: ({ "wdth": 87.5 })
        }
    }

    readonly property var transition: QtObject {
        id: trans

        property int velocity: 850

        readonly property var easing: QtObject {
            id: easingObj

            readonly property var bezierCurve: QtObject {
                id: curves

                readonly property list<real> easeInOut: [0.42, 0.00, 0.58, 1.00, 1, 1]
                readonly property list<real> easeIn: [0, 1, 1, 1, 1, 1]
                readonly property list<real> easeOut: [1, 0, 1, 1, 1, 1]
                readonly property list<real> scroll: [0.0, 0.0, 0.25, 1.0, 1, 1]
            }
        }

        property Component color: Component {
            ColorAnimation {
                duration: 80
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
            }
        }

        property Component opacity: Component {
            NumberAnimation {
                duration: 120
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
            }
        }

        property Component resize: Component {
            NumberAnimation {
                duration: 200
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
            }
        }

        property Component enter: Component {
            NumberAnimation {
                duration: 250
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
            }
        }

        property Component exit: Component {
            NumberAnimation {
                duration: 250
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeOut
            }
        }

        property Component move: Component {
            NumberAnimation {
                duration: 170
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeInOut
            }
        }

        property Component rotate: Component {
            NumberAnimation {
                duration: 170
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeInOut
            }
        }

        property Component anchor: Component {
            AnchorAnimation {
                duration: 160
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
            }
        }

        property Component longMovement: Component {
            NumberAnimation {
                duration: 1000
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
            }
        }

        property Component scroll: Component {
            NumberAnimation {
                duration: 250
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.scroll
            }
        }
    }

    function isThemeIcon(source: url): bool {
        return source.toString().startsWith("image://icon/");
    }

    // Icon themes draw some icons differently at 16 and 22 px, even white ones for a dark panel. Ask
    // for the large drawing, an even multiple of the size, so an app looks the same everywhere
    function iconPixels(source: url, pixels: int): int {
        return root.isThemeIcon(source) ? pixels * Math.ceil(48 / pixels) : pixels;
    }

    // The name an app has in this style: File Explorer, Terminal... Also for a window without an entry
    function appName(appId: string, ownName: string): string {
        const identity = root.services?.apps?.identity ? root.services.apps.identity(appId) : null;
        if (identity?.overridden && identity.name)
            return String(identity.name);
        return ownName !== "" ? ownName : appId;
    }
}
