// SPDX-License-Identifier: GPL-3.0-or-later
// Answers the buttons and keys for pictures, recordings and colours: with the panel of the style when
// it has one, else with Caelestia's own. Keys: Hyprland's event "muda-shell>>capture>>MODE", with the
// modes of services.capture.asked, "record-sound" and "record-region".
// The recorder panel (slot "recorder": 3-2-1, the strip while it records, Windows+G) comes from the
// style too; a style without one, and Caelestia itself, get the one of the nothing style in their colours.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.modules.overlays
import qs.services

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

    function ask(mode: string, sound: bool): void {
        const screen = Screens.screens.find(s => s.name === Hypr.focusedMonitor?.name) ?? Screens.screens[0];
        if (!screen || (mode !== "screen" && root.services.session.locked))
            return;
        if (mode.startsWith("record") && (root.capture.recording || root.capture.counting > 0)) {
            root.capture.stopRecording();
        } else if (mode === "screen") {
            root.capture.screenshotArea(screen.x, screen.y, screen.width, screen.height, false, null);
        } else if (mode === "record") {
            root.capture.startRecording(screen.name, sound);
        } else if (mode === "replay") {
            root.capture.saveReplay();
        } else if (mode === "color") {
            root.picking = true;
        } else if (root.hasPanel) {
            root.capture.startWithVideo = mode === "record-region";
            root.capture.startWithSound = sound;
            root.bus.open("screenshot", screen.name);
        } else if (mode === "region") {
            picture.open = true;
        } else if (mode === "record-region") {
            area.sound = sound;
            area.open = true;
        }
    }

    Connections {
        target: root.capture

        function onAsked(mode: string, sound: bool): void {
            root.ask(mode, sound);
        }
    }

    // Colours for a panel and for OBS: of the style, else of Caelestia
    readonly property var colours: {
        const c = Colours.palette;
        const t = root.tokens;
        const light = t ? root.services.profile.mode === "light" : Colours.mode === ColoursImpl.Light;
        // The tokens of the windows style are its dark ones
        const own = t && !(light && Qt.color(t.bg).hslLightness < 0.5) ? t : null;
        const base = own ?? (t ? { bg: "#f3f3f3", surface: "#fbfbfb", fg: "#1a1a1a", muted: "#5c5c5c", border: "#d9d9d9", accent: t.accent } : {
            bg: String(c.surface), surface: String(c.surfaceContainer), raised: String(c.surfaceContainerHigh), fg: String(c.onSurface),
            muted: String(c.onSurfaceVariant), accent: String(c.primary), border: String(c.surfaceContainerHighest)
        });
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
    }

    LazyLoader {
        active: !root.hasRecorder && (own.wanted || root.capture.counting > 0 || root.capture.recording)

        Scope {
            Component.onCompleted: own.make()
            Component.onDestruction: own.drop()
        }
    }

    QtObject {
        id: own

        property bool wanted: false
        property var panel: null
        property string screenName: ""

        function make(): void {
            const screen = Screens.screens.find(s => s.name === (own.screenName || root.capture.recordScreen)) ?? Screens.screens[0];
            const dir = Quickshell.env("MUDA_PROFILES_ROOT") || Quickshell.shellPath("../prototype/profiles");
            const part = Qt.createComponent(`file://${dir}/slots/recorder/nothing/Surface.qml`);
            own.panel = part.createObject(root, { screen: screen, committed: true, bus: ownBus, services: root.services, tokens: root.colours });
            if (!own.panel)
                console.warn(`Recorder panel: ${part.errorString()}`);
            else if (own.wanted)
                ownBus.open("recorder", screen.name);
            part.destroy();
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
        target: ownBus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (!isOpen) {
                own.wanted = false;
                own.screenName = "";
            }
        }
    }

    Connections {
        target: root.capture

        function onChooseMark(): void {
            if (root.hasRecorder)
                root.bus.open("recorder", Hypr.focusedMonitor?.name ?? "");
            else if (!own.wanted)
                own.toggle();
        }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "custom" && String(event.data).trim() === "muda-shell>>toggle>>recorder" && !root.hasRecorder) {
                own.toggle();
                return;
            }
            const start = "muda-shell>>capture>>";
            const data = event.name === "custom" ? String(event.data ?? "") : "";
            if (!data.startsWith(start))
                return;
            const mode = data.slice(start.length).trim();
            root.ask(mode === "record-sound" ? "record" : mode, mode === "record-sound");
        }
    }

    Connections {
        target: root.bus

        // Opened in another way, the panel starts with pictures
        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot === "screenshot" && !isOpen) {
                root.capture.startWithVideo = false;
                root.capture.startWithSound = false;
            }
        }
    }

    Connections {
        target: root.services.session

        function onLockedChanged(): void {
            if (root.services.session.locked)
                root.picking = false;
        }
    }

    CaptureOverlay {
        id: picture

        canReadText: root.capture.canReadText
        onTextWanted: path => root.capture.copyTextOf(path)
    }

    RegionSelectOverlay {
        id: area

        property bool sound: false

        // The overlay fades out first, or it would be in the video
        onSelected: region => {
            wait.region = region;
            wait.start();
        }
    }

    Timer {
        id: wait

        property rect region

        interval: 600
        onTriggered: root.capture.recordArea(region.x, region.y, region.width, region.height, area.sound)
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
                Quickshell.execDetached(["notify-send", "-a", Tr.tr("Color picker"), "-i", "color-picker", Tr.tr("Color copied"), colour]);
            }
        }
    }
}
