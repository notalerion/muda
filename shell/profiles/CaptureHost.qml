// SPDX-License-Identifier: GPL-3.0-or-later
// Answers the buttons and keys for pictures, recordings and colours: with the panel of the style when
// it has one, else with Caelestia's own. Keys: Hyprland's event "muda-shell>>capture>>MODE", with the
// modes of services.capture.asked, "record-sound" and "record-region".
// The recorder panel (slot "recorder": 3-2-1, the strip while it records, Windows+G) comes from the
// style too; a style without one, and Caelestia itself, get the one of Caelestia (modules/recorder).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import Caelestia.Services
import qs.components
import qs.components.annotation
import qs.modules.look
import qs.modules.overlays
import qs.modules.recorder
import qs.pieces
import qs.services
import qs.utils
import "services"

Scope {
    id: root

    required property var services
    required property SlotBus bus
    // The style brings its own panel
    required property bool hasPanel
    // The colours of the style, null for Caelestia itself
    required property var tokens
    // The style brings its own recorder panel
    required property bool hasRecorder

    readonly property var capture: root.services.capture
    property bool picking: false

    function openPicker(): void {
        if (root.hasPanel)
            root.bus.open("screenshot", Hypr.focusedMonitor?.name ?? Screens.screens[0]?.name ?? "");
        else
            picture.open = true;
    }

    function ask(mode: string, sound: bool): void {
        if (mode === "long-done")
            return root.capture.longPicture.finish();
        if (mode === "long-drop")
            return root.capture.longPicture.drop();
        if (mode === "stop-waiting" || (root.capture.isWaiting && mode.endsWith("region"))) {
            root.capture.endWait();
            return;
        }
        const screen = Screens.screens.find(s => s.name === Hypr.focusedMonitor?.name) ?? Screens.screens[0];
        if (!screen || (mode !== "screen" && root.services.session.locked))
            return;
        if (mode.startsWith("record") && (root.capture.recording || root.capture.counting > 0)) {
            root.capture.stopRecording();
            return;
        }
        if (sound && !root.capture.sound)
            root.capture.set("sound", true);
        if (mode === "screen") {
            root.capture.screenshotArea(screen.x, screen.y, screen.width, screen.height, false, null);
        } else if (mode === "record") {
            root.capture.startRecording(screen.name);
        } else if (mode === "replay") {
            root.capture.saveReplay();
        } else if (mode === "color") {
            root.picking = true;
        } else if (root.hasPanel) {
            root.capture.startWithVideo = mode === "record-region";
            root.bus.toggle("screenshot", screen.name);
        } else if (mode === "region") {
            picture.open = true;
        } else if (mode === "record-region") {
            area.open = true;
        }
    }

    Connections {
        target: root.capture

        function onAsked(mode: string, sound: bool): void {
            root.ask(mode, sound);
        }
        function onFrozen(): void {
            root.openPicker();
        }
        function onDrawingAsked(file: string, screen: string): void {
            if (screen !== "" && screen !== Hypr.focusedMonitor?.name)
                Hypr.dispatch(`hl.dsp.focus({ monitor = ${Hypr.luaString(screen)} })`);
            drawing.createObject(root, { file: file });
        }
        function onChooseMark(): void {
            if (root.hasRecorder)
                root.bus.open("recorder", Hypr.focusedMonitor?.name ?? "");
            else if (!own.wanted)
                own.toggle();
        }
    }

    Component {
        id: drawing

        AnnotationWindow {
            id: paper

            look: Look.own ? caelestiaLook : styleLook
            onSaved: path => root.capture.keepPicture(path, kept => {
                if (!paper)
                    return;
                if (kept)
                    paper.destroy();
                else
                    paper.busy = false;
            })
            onCopied: path => {
                CUtils.deleteFile(Paths.address(path));
                paper.destroy();
            }
            onFailed: root.capture.sayNotDrawn(Tr.tr("The picture could not be saved. Is the disk full?"))
            onUnreadable: {
                root.capture.sayNotDrawn(Tr.tr("The picture is not there any more"));
                paper.destroy();
            }
            onCancelled: paper.destroy()
            Component.onDestruction: Broom.sweep()
        }
    }

    AnnotationLook {
        id: caelestiaLook
    }

    AnnotationLook {
        id: styleLook

        soft: false
        ground: Look.windowBg
        bar: Look.bg
        ink: Look.fg
        quietInk: Look.subfg
        plate: Look.cardHover
        button: Look.quiet
        buttonInk: Look.quietFg
        strong: Look.button
        strongInk: Look.buttonFg
        buttonRadius: Look.buttonRadius
        sheetRadius: Look.radius
        words: Qt.font({ family: Look.smallFont, pixelSize: Look.text })
        letters: Qt.font({ family: Look.font, pointSize: Tokens.font.body.medium.pointSize })
        pen: Look.bad
        behindLetters: Look.bg
        pens: [Look.bad, Qt.color("#f5c518"), Qt.color("#2f7de1"), Qt.color("#ffffff"), Qt.color("#000000")]
        grounds: [Look.bg, Look.fg, Qt.color("#f5c518"), Look.bad]
    }

    // Colours for a panel and for OBS: of the style, else of Caelestia
    readonly property var colours: {
        const t = root.tokens;
        const light = (t ? root.services.profile : PlainLook.tokens).mode === "light";
        // The tokens of the windows style are its dark ones
        const own = t && !(light && Qt.color(t.bg).hslLightness < 0.5) ? t : null;
        const base = own ?? (t ? { bg: "#f3f3f3", surface: "#fbfbfb", fg: "#1a1a1a", muted: "#5c5c5c", border: "#d9d9d9", accent: t.accent } : PlainLook.tokens);
        return Object.assign({ raised: base.surface }, base, { mode: light ? "light" : "dark" });
    }

    Binding {
        target: root.capture.obs
        property: "look"
        value: {
            const c = root.colours;
            const hex = v => String(Qt.color(v)).slice(-6).replace(/^/, "#");
            const deep = f => hex(Qt.darker(c.accent, f));
            const light = c.mode === "light";
            // White text sits on the accent
            return {
                dark: !light,
                vars: {
                    bg_window: hex(c.bg), bg_base: hex(c.surface), bg_preview: hex(c.bg),
                    grey1: hex(c.muted), grey2: hex(Qt.lighter(c.border, light ? 1 : 1.5)), grey3: hex(Qt.lighter(c.border, light ? 1.05 : 1.3)), grey4: hex(light ? c.surface : c.border),
                    grey5: hex(c.raised), grey6: hex(c.surface), grey7: hex(c.bg), grey8: hex(light ? c.border : c.bg),
                    primary: light ? hex(Qt.lighter(c.accent, 1.7)) : deep(1.4), primary_light: light ? hex(Qt.lighter(c.accent, 1.9)) : hex(c.accent),
                    primary_lighter: hex(c.accent), primary_dark: light ? hex(Qt.lighter(c.accent, 1.5)) : deep(1.8),
                    text: hex(c.fg), text_muted: hex(c.muted), border_color: hex(c.border)
                }
            };
        }
    }

    SlotBus {
        id: ownBus

        onSlotOpenChanged: (slot, screenName, isOpen) => {
            if (!isOpen) {
                own.wanted = false;
                own.screenName = "";
            }
        }
    }

    LazyLoader {
        active: !root.hasRecorder && (own.wanted || root.capture.counting > 0 || root.capture.recording)

        Scope {
            Component.onCompleted: own.make()
            Component.onDestruction: own.drop()
        }
    }

    Component {
        id: recorder

        RecorderPanel {}
    }

    QtObject {
        id: own

        property bool wanted: false
        property var panel: null
        property string screenName: ""

        function make(): void {
            const screen = Screens.screens.find(s => s.name === (own.screenName || root.capture.recordScreen)) ?? Screens.screens[0];
            own.panel = recorder.createObject(root, { screen: screen, committed: true, bus: ownBus, services: root.services, tokens: root.colours });
            if (own.wanted)
                ownBus.open("recorder", screen.name);
        }

        function drop(): void {
            own.panel?.destroy();
            own.panel = null;
        }

        function toggle(): void {
            const name = Hypr.focusedMonitor?.name ?? "";
            if (own.wanted) {
                ownBus.close("recorder", own.screenName);
                return;
            }
            if (root.services.session.locked)
                return;
            own.screenName = name;
            own.wanted = true;
            // Already there for the strip
            if (own.panel)
                ownBus.open("recorder", own.panel.screen.name);
        }
    }

    Connections {
        target: Hypr

        function onTold(topic: string, text: string): void {
            if (topic === "toggle" && text === "recorder" && !root.hasRecorder)
                own.toggle();
            else if (topic === "capture")
                root.ask(text === "record-sound" ? "record" : text, text === "record-sound");
        }
    }

    Connections {
        target: root.bus

        // Opened in another way, the panel starts with pictures
        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "screenshot" || isOpen)
                return;
            root.capture.startWithVideo = false;
            root.capture.thaw();
        }
    }

    function endPicture(): void {
        root.capture.endWait();
        root.capture.longPicture.finish();
    }

    Connections {
        target: SessionManager

        function onLockedChanged(): void {
            if (!SessionManager.locked)
                return;
            root.picking = false;
            picture.open = false;
            root.endPicture();
        }
        function onAboutToSleep(): void {
            root.endPicture();
        }
    }

    Connections {
        target: Screens

        function onScreensChanged(): void {
            root.endPicture();
        }
    }

    CaptureCount {
        screen: root.hasPanel ? null : Screens.screens.find(s => s.name === root.capture.waitScreen) ?? null
        capture: root.capture
        style: "default"

        content: StyledRect {
            implicitWidth: 56
            implicitHeight: 56
            radius: Tokens.rounding.full
            color: Colours.palette.primaryContainer

            StyledText {
                anchors.centerIn: parent
                text: String(root.capture.waiting)
                color: Colours.palette.onPrimaryContainer
                font: Tokens.font.body.large
            }
        }
    }

    CaptureOverlay {
        id: picture

        property var scrolled: null

        canReadText: root.capture.canReadText
        secondsToWait: root.capture.secondsToWait
        stills: root.capture.stills
        onWaitAsked: seconds => root.capture.wait(seconds, Hypr.focusedMonitor?.name ?? "")
        onChosen: (r, readText) => {
            const stills = root.capture.takeStills();
            if (readText)
                root.capture.copyTextArea(r.x, r.y, r.width, r.height, stills);
            else
                root.capture.screenshotArea(r.x, r.y, r.width, r.height, false, null, stills);
        }
        onLongAsked: region => picture.scrolled = region
        onGone: {
            const region = picture.scrolled;
            picture.scrolled = null;
            root.capture.thaw();
            if (region)
                root.capture.longArea(region.x, region.y, region.width, region.height, false);
        }
        onTextWanted: path => root.capture.copyTextOf(path)
        onSaved: path => root.capture.takePicture(path)
        onCopied: path => CUtils.deleteFile(Paths.address(path))
        onFailed: root.capture.sayNotTaken()
        onUnsupported: root.capture.sayNotTaken()
    }

    LongPictureCard {
        longPicture: root.capture.longPicture
    }

    CodesCard {
        codes: root.services.codes
    }

    RegionSelectOverlay {
        id: area

        property var chosen: null

        onSelected: region => area.chosen = region
        onGone: {
            const region = area.chosen;
            area.chosen = null;
            if (region)
                root.capture.recordArea(region.x, region.y, region.width, region.height, false);
        }
    }

    Notices {
        id: notices

        app: Tr.tr("Color picker")
    }

    LazyLoader {
        active: root.picking

        ColorPick {
            look: {
                const c = Colours.palette;
                const t = root.tokens;
                if (!t)
                    return { bg: c.surfaceContainer, fg: c.onSurface, border: c.outlineVariant, font: Tokens.font.mono.small.family, radius: 16 };
                const light = root.services.profile.mode === "light";
                return {
                    bg: light ? "#f9f9f9" : t.surface,
                    fg: light ? "#1a1a1a" : t.fg,
                    border: light ? "#d0d0d0" : t.border,
                    font: t.fontFamily ?? "Space Mono",
                    radius: 8
                };
            }
            onCancelled: root.picking = false
            onPicked: colour => {
                root.capture.copyText(colour);
                root.capture.colorPicked(colour);
                root.picking = false;
                notices.tell(Tr.tr("Color copied"), String(colour), "color-picker");
            }
        }
    }
}
