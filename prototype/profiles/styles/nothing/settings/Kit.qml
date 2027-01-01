// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph Settings kit palette, typography, metrics, and icon aliases.
import QtQuick
import ".."
import "../glyph" as Glyph
import "pages"
import qs.pieces

QtObject {
    id: root

    property var tokens: ({})
    property var registry: null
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
    readonly property var accentColors: root.tokens.accents ?? []

    // One red accent (Nothing signature red; respects user accent token override)
    readonly property color accent: root.tokens.accent ?? root.fg
    readonly property color accentFg: Tint.textOn(root.accent)
    // Plates and lines only: black stays black
    function tinted(grey) {
        return Tint.tinted(grey, root.accent, Number(root.tokens?.tint ?? 0));
    }
    readonly property color danger: root.dark ? "#ec3b44" : "#c4141c"

    readonly property bool schemed: root.tokens?.quiet !== undefined
    function own(name: string, usual: var): color {
        return root.schemed ? root.tokens[name] : usual;
    }

    // 7-step Nothing monochrome ramp (black, white, neutral greys)
    readonly property color bg: root.own("bg", root.dark ? "#000000" : "#e9e9e9")
    readonly property color navBg: root.own("bg", root.dark ? "#000000" : "#e9e9e9")
    readonly property color navHover: root.own("surface", root.tinted(root.dark ? "#141414" : "#dedede"))
    readonly property color navActive: root.own("raised", root.tinted(root.dark ? "#1a1a1a" : "#ffffff"))
    readonly property color cardColor: "transparent"
    readonly property color cardHover: root.own("raised", root.tinted(root.dark ? "#1a1a1a" : "#f4f4f4"))
    readonly property color cardPressed: root.own("border", root.tinted(root.dark ? "#222222" : "#e6e6e6"))
    readonly property color cardBorderColor: root.own("border", root.tinted(root.dark ? "#262626" : "#d4d4d4"))
    readonly property color windowBorder: root.own("border", root.tinted(root.dark ? "#2a2a2a" : "#c8c8c8"))
    readonly property color dividerColor: root.own(root.tokens?.contrast ? "border" : "raised", root.tinted(root.dark ? "#1f1f1f" : "#d8d8d8"))

    readonly property color fg: root.own("fg", root.dark ? "#f2f2f2" : "#0b0b0b")
    readonly property color ink: root.own("bg", root.dark ? "#000000" : "#ffffff")
    readonly property color subfg: root.own("muted", root.dark ? "#8c8c8c" : "#666666")
    readonly property color mutedFg: root.own("muted", root.dark ? "#8c8c8c" : "#666666")
    readonly property color sectionColor: root.own("muted", root.dark ? "#8c8c8c" : "#5c5c5c")

    readonly property color plate: root.own("surface", root.tinted(root.dark ? "#0e0e0e" : "#ffffff"))
    readonly property color tile: root.own("raised", root.tinted(root.dark ? "#1a1a1a" : "#f1f1f1"))
    readonly property color quiet: root.own("quiet", root.dark ? "#4a4a4a" : "#b8b8b8")

    readonly property color inputBg: root.own("surface", root.tinted(root.dark ? "#0a0a0a" : "#ffffff"))
    readonly property color inputBorder: root.own("border", root.tinted(root.dark ? "#2a2a2a" : "#cfcfcf"))

    readonly property color trackBg: root.own("border", root.tinted(root.dark ? "#262626" : "#d4d4d4"))
    readonly property color trackFill: root.own("fg", root.dark ? "#f2f2f2" : "#0b0b0b")
    readonly property color thumbOuter: root.own("fg", root.dark ? "#f2f2f2" : "#0b0b0b")
    readonly property color switchOffBg: root.own("surface", root.tinted(root.dark ? "#0e0e0e" : "#e9e9e9"))
    readonly property color switchOffBorder: root.own("muted", root.dark ? "#5c5c5c" : "#848484")
    readonly property color switchOffKnob: root.own("muted", root.dark ? "#8c8c8c" : "#5c5c5c")
    readonly property color closeHover: root.accent

    // Typography: Doto (dot-matrix headings), Space Grotesk (UI), Space Mono (metadata/readouts)
    // The style's own files, held while this kit lives. A list of the installed families, taken once, missed them
    Component.onCompleted: GlyphFontStore.retain()
    readonly property string dotFont: GlyphFontStore.dot
    readonly property string fontFamily: GlyphFontStore.ui
    readonly property string monoFont: GlyphFontStore.mono

    function text(pixels: real): real {
        return Math.round(pixels * (Glyph.Theme.services?.access?.shellText ?? 1));
    }

    readonly property bool wholeScreen: true
    readonly property color markColor: root.fg
    readonly property color markInk: root.ink
    readonly property int pointWidth: 12
    readonly property int pointHeight: 12
    readonly property bool bareCards: true
    readonly property bool dottedLines: true

    // Layout metrics consumed by shell/modules/nexus/common/*
    readonly property int cardRadius: 16
    readonly property int groupedRadius: 6
    readonly property int cardBorderWidth: 0
    readonly property int navWidth: 268
    readonly property int maxContentWidth: 900
    readonly property int sectionSpacing: 28
    readonly property int noteBelow: 16
    readonly property int notePadding: 0
    readonly property int rowSpacing: 0

    readonly property var barClock: ["seconds"]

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
        Headline: Qt.resolvedUrl("Headline.qml"),
        FoldRow: Qt.resolvedUrl("FoldRow.qml"),
        TimesRow: Qt.resolvedUrl("TimesRow.qml"),
        LevelRow: Qt.resolvedUrl("LevelRow.qml"),
        DesktopWays: Qt.resolvedUrl("DesktopWays.qml"),
        StateHead: Qt.resolvedUrl("StateHead.qml"),
        LevelBar: Qt.resolvedUrl("LevelBar.qml"),
        GraphRow: Qt.resolvedUrl("GraphRow.qml"),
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
            restart_alt: "refresh",
            signal_wifi_0_bar: "wifi",
            network_wifi_1_bar: "wifi",
            network_wifi_2_bar: "wifi",
            network_wifi_3_bar: "wifi",
            signal_wifi_off: "network_off",
            vpn_key: "lock",
            swap_vert: "upload",
            vpn_key_off: "lock_open",
            desktop_windows: "monitor",
            deployed_code: "apps",
            developer_board: "memory",
            front_hand: "priority_high",
            article: "info",
            draft: "draft",
            description: "draft",
            folder_open: "folder",
            cleaning_services: "delete",
            expand_more: "chevron_down",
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
            open_in_new: "open_in_new",
            upload_file: "upload",
            add: "plus",
            add_circle: "add_circle",
            airplane: "airplane",
            apps: "apps",
            arrow_back: "arrow_back",
            bluetooth: "bluetooth",
            bluetooth_searching: "bluetooth",
            bookmark: "bookmark",
            home: "home",
            school: "home",
            work: "home",
            location_on: "location_on",
            logout: "logout",
            sports_esports: "games",
            stadia_controller: "games",
            photo_camera: "camera",
            screen_share: "monitor",
            text_fields: "font",
            format_size: "text_size",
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
            security_key: "key",
            keyboard: "keyboard",
            lan: "lan",
            lightbulb: "lightbulb",
            language: "globe",
            translate: "globe",
            keyboard_command_key: "keyboard",
            public: "globe",
            calendar_month: "schedule",
            sync: "update",
            groups: "person",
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
            help: "priority_high",
            brightness_6: "lightbulb",
            mouse: "mouse",
            swipe: "mouse",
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
            verified: "check",
            check_circle: "check",
            build_circle: "build",
            cloud_done: "check",
            sync_problem: "error",
            backup: "history",
            settings_backup_restore: "history",
            restore_page: "history",
            refresh: "update",
            usb: "hard_drive",
            stop: "pause",
            print: "print",
            file_copy: "folder_copy",
            fact_check: "check",
            share: "send",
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
