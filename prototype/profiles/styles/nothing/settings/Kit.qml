// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph Settings kit palette, typography, metrics, and icon aliases.
import QtQuick
import "pages"
import "../../windows/Tint.js" as Tint

QtObject {
    id: root

    property var tokens: ({})
    property string modeOverride: ""

    // Pages only this style has
    property var translate: null
    readonly property PageTable table: PageTable {
        kit: root
    }

    function tr(text: string): string {
        return typeof root.translate === "function" ? String(root.translate(text) ?? text) : text;
    }

    readonly property bool dark: {
        const mode = root.modeOverride !== "" ? root.modeOverride : String(root.tokens?.mode ?? "dark");
        return mode !== "light";
    }

    // Its red first, then what goes with black and white. The last one is for no colour at all
    readonly property var accentColors: ["#d71921", "#ff5a1f", "#f5c518", "#3ba55d", "#2f7de1", "#8c8c8c"]

    // One red accent (Nothing signature red; respects user accent token override)
    readonly property color accent: root.tokens?.accent ?? "#d71921"
    readonly property color accentFg: Tint.textOn(root.accent)
    // Plates and lines only: black stays black
    function tinted(grey) {
        return Tint.tinted(grey, root.accent, Number(root.tokens?.tint ?? 0));
    }
    readonly property color danger: "#d71921"

    // 7-step Nothing monochrome ramp (black, white, neutral greys)
    readonly property color bg: root.dark ? "#000000" : "#e9e9e9"
    readonly property color navBg: root.dark ? "#000000" : "#e9e9e9"
    readonly property color navHover: root.tinted(root.dark ? "#141414" : "#dedede")
    readonly property color navActive: root.tinted(root.dark ? "#1a1a1a" : "#ffffff")
    readonly property color cardColor: root.tinted(root.dark ? "#0e0e0e" : "#ffffff")
    readonly property color cardHover: root.tinted(root.dark ? "#1a1a1a" : "#f4f4f4")
    readonly property color cardPressed: root.tinted(root.dark ? "#222222" : "#e6e6e6")
    readonly property color cardBorderColor: root.tinted(root.dark ? "#262626" : "#d4d4d4")
    readonly property color windowBorder: root.tinted(root.dark ? "#2a2a2a" : "#c8c8c8")
    readonly property color dividerColor: root.tinted(root.dark ? "#1f1f1f" : "#d8d8d8")

    readonly property color fg: root.dark ? "#f2f2f2" : "#0b0b0b"
    readonly property color ink: root.dark ? "#000000" : "#ffffff"
    readonly property color subfg: root.dark ? "#8c8c8c" : "#666666"
    readonly property color mutedFg: root.dark ? "#5c5c5c" : "#848484"
    readonly property color sectionColor: root.dark ? "#8c8c8c" : "#5c5c5c"

    readonly property color inputBg: root.tinted(root.dark ? "#0a0a0a" : "#ffffff")
    readonly property color inputBorder: root.tinted(root.dark ? "#2a2a2a" : "#cfcfcf")
    readonly property color inputFocusBorder: root.dark ? "#f2f2f2" : "#0b0b0b"

    readonly property color trackBg: root.tinted(root.dark ? "#262626" : "#d4d4d4")
    readonly property color trackFill: root.dark ? "#f2f2f2" : "#0b0b0b"
    readonly property color thumbOuter: root.dark ? "#f2f2f2" : "#0b0b0b"
    readonly property color thumbInner: root.dark ? "#000000" : "#ffffff"
    readonly property color switchOnBg: root.dark ? "#f2f2f2" : "#0b0b0b"
    readonly property color switchOnKnob: root.dark ? "#000000" : "#ffffff"
    readonly property color switchOffBg: root.tinted(root.dark ? "#0e0e0e" : "#e9e9e9")
    readonly property color switchOffBorder: root.dark ? "#5c5c5c" : "#848484"
    readonly property color switchOffKnob: root.dark ? "#8c8c8c" : "#5c5c5c"
    readonly property color closeHover: root.accent

    // Typography: Doto (dot-matrix headings), Space Grotesk (UI), Space Mono (metadata/readouts)
    // Loaded process-wide by styles/nothing/GlyphFonts.qml; clean fallbacks if absent.
    readonly property var fontFamilies: Qt.fontFamilies()

    readonly property string dotFont: {
        const families = root.fontFamilies;
        const preferred = ["Doto", "Space Mono", "JetBrainsMono Nerd Font", "Noto Sans Mono"];
        for (let i = 0; i < preferred.length; i++) {
            if (families.includes(preferred[i]))
                return preferred[i];
        }
        return "monospace";
    }

    readonly property string fontFamily: {
        const families = root.fontFamilies;
        const preferred = [
            "Space Grotesk",
            String(root.tokens?.fontFamily ?? "").trim(),
            "Noto Sans"
        ];
        for (let i = 0; i < preferred.length; i++) {
            if (preferred[i] !== "" && families.includes(preferred[i]))
                return preferred[i];
        }
        return "Noto Sans";
    }

    readonly property string monoFont: {
        const families = root.fontFamilies;
        const preferred = ["Space Mono", "JetBrainsMono Nerd Font", "Noto Sans Mono"];
        for (let i = 0; i < preferred.length; i++) {
            if (families.includes(preferred[i]))
                return preferred[i];
        }
        return "monospace";
    }

    // Layout metrics consumed by shell/modules/nexus/common/*
    readonly property int cardRadius: 16
    readonly property int groupedRadius: 6
    readonly property int cardBorderWidth: 1
    readonly property int navWidth: 268
    readonly property int maxContentWidth: 960
    readonly property int sectionSpacing: 16

    readonly property var controls: ({
        WindowFrame: Qt.resolvedUrl("WindowFrame.qml"),
        NavPane: Qt.resolvedUrl("NavPane.qml"),
        PageBase: Qt.resolvedUrl("PageBase.qml"),
        SectionHeader: Qt.resolvedUrl("SectionHeader.qml"),
        SliderRow: Qt.resolvedUrl("SliderRow.qml"),
        ToggleRow: Qt.resolvedUrl("ToggleRow.qml"),
        RowButton: Qt.resolvedUrl("RowButton.qml"),
        OptionRow: Qt.resolvedUrl("OptionRow.qml"),
        InfoRow: Qt.resolvedUrl("InfoRow.qml"),
        SelectRow: Qt.resolvedUrl("SelectRow.qml"),
        StepperRow: Qt.resolvedUrl("StepperRow.qml"),
        TextFieldRow: Qt.resolvedUrl("TextFieldRow.qml")
    })

    function icon(materialName: string): string {
        const name = String(materialName ?? "").trim();
        if (name === "")
            return "";
        const aliases = ({
            laptop: "laptop",
            draft: "draft",
            folder_copy: "folder_copy",
            upload: "upload",
            download: "download",
            error: "error",
            send: "send",
            content_paste: "content_paste",
            qr_code: "qr_code",
            link_off: "link_off",
            skip_previous: "skip_previous",
            play_arrow: "play_arrow",
            pause: "pause",
            skip_next: "skip_next",
            open: "open",
            smartphone: "smartphone",
            tablet: "tablet",
            tv: "tv",
            computer: "computer",
            videocam: "videocam",
            notifications_active: "notifications_active",
            open_in_new: "open",
            upload_file: "upload",
            add: "plus",
            add_circle: "add_circle",
            airplane: "airplane",
            apps: "apps",
            arrow_back: "arrow_back",
            bluetooth: "bluetooth",
            bluetooth_searching: "bluetooth",
            bookmark: "bookmark",
            build: "build",
            camera: "camera",
            check: "check",
            chevron_down: "chevron_down",
            chevron_right: "chevron_right",
            close: "close",
            construction: "build",
            dashboard: "dashboard",
            delete: "delete",
            delete_forever: "delete",
            devices: "devices_other",
            devices_other: "devices_other",
            dns: "dns",
            dock_to_bottom: "dock_to_bottom",
            dock_to_right: "dock_to_right",
            edit: "edit",
            ethernet: "ethernet",
            expand_content: "expand_content",
            extension: "extension",
            folder: "folder",
            font: "font",
            games: "games",
            globe: "globe",
            graphic_eq: "graphic_eq",
            hard_drive: "hard_drive",
            history: "history",
            headphones: "speaker",
            info: "info",
            key: "key",
            keyboard: "keyboard",
            lan: "lan",
            lightbulb: "lightbulb",
            language: "globe",
            link: "link",
            lock: "lock",
            lock_open: "lock_open",
            memory: "memory",
            menu: "menu",
            mic: "mic",
            mic_none: "mic",
            mic_off: "mic_off",
            minus: "minus",
            monitor: "monitor",
            mouse: "mouse",
            music_note: "music_note",
            music_off: "music_off",
            no_sound: "volume_off",
            notifications: "notifications",
            notifications_off: "notifications_off",
            palette: "palette",
            person: "person",
            photo_library: "photo_library",
            play_circle: "play_circle",
            plus: "plus",
            power: "power",
            priority_high: "priority_high",
            router: "router",
            schedule: "schedule",
            search: "search",
            security: "security",
            settings: "settings",
            settings_ethernet: "lan",
            shuffle: "shuffle",
            signal_cellular_alt: "signal",
            signal_wifi_4_bar: "wifi",
            speaker: "speaker",
            speed: "speed",
            terminal: "terminal",
            text_size: "text_size",
            tune: "tune",
            update: "update",
            volume_down: "volume_down",
            volume_mute: "volume_mute",
            volume_off: "volume_off",
            volume_up: "volume_up",
            wallpaper: "photo_library",
            web_asset: "web_asset",
            widgets: "widgets",
            wifi: "wifi",
            wifi_find: "wifi",
            workspaces: "workspaces"
        });
        return aliases[name] ?? "";
    }
}
