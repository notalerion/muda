// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph Settings kit palette, typography, metrics, and icon aliases.
import QtQuick
import ".."
import "../glyph" as Glyph
import "pages"
import "signs.js" as Signs
import qs.pieces

StyleKit {
    id: root

    // Pages only this style has
    readonly property PageTable table: PageTable {
        kit: root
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

    folder: Qt.resolvedUrl(".").toString().replace(/\/$/, "")
    rows: ["WindowFrame", "NavPane", "PageBase", "SectionHeader", "SliderRow", "ToggleRow", "RowButton", "OptionRow", "InfoRow", "Headline", "FoldRow", "TimesRow", "LevelRow", "DesktopWays", "StateHead", "LevelBar", "GraphRow", "SelectRow", "StepperRow", "TextFieldRow"]
    signs: Signs.signs

    aliases: ({
        restart_alt: "update",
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
        description: "draft",
        folder_open: "folder",
        cleaning_services: "delete",
        expand_more: "chevron_down",
        upload_file: "upload",
        add: "plus",
        bluetooth_searching: "bluetooth",
        school: "home",
        work: "home",
        sports_esports: "games",
        stadia_controller: "games",
        photo_camera: "camera",
        screen_share: "monitor",
        text_fields: "font",
        format_size: "text_size",
        construction: "build",
        delete_forever: "delete",
        devices: "devices_other",
        headphones: "speaker",
        security_key: "key",
        language: "globe",
        translate: "globe",
        keyboard_command_key: "keyboard",
        public: "globe",
        calendar_month: "schedule",
        sync: "update",
        groups: "person",
        mic_none: "mic",
        help: "priority_high",
        brightness_6: "lightbulb",
        swipe: "mouse",
        no_sound: "volume_off",
        settings_ethernet: "lan",
        signal_cellular_alt: "signal",
        signal_wifi_4_bar: "wifi",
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
        file_copy: "folder_copy",
        fact_check: "check",
        share: "send",
        wallpaper: "photo_library",
        wifi_find: "wifi",
        account_circle: "person",
        add_link: "link",
        admin_panel_settings: "shield",
        arrow_upward: "upload",
        backlight_high: "brightness",
        battery_saver: "battery",
        block: "close",
        checklist: "list",
        cloud_backup: "cloud",
        coffee: "awake",
        content_copy: "folder_copy",
        difference: "folder_copy",
        emergency_home: "warning",
        expand_less: "chevron_up",
        eye: "visibility",
        format_bold: "font",
        healing: "build",
        home_work: "home",
        hotel: "sleep",
        hourglass_top: "schedule",
        ios_share: "share",
        keyboard_arrow_down: "chevron_down",
        keyboard_arrow_up: "chevron_up",
        monitor_heart: "speed",
        new_releases: "info",
        outgoing_mail: "mail",
        remove_moderator: "shield",
        rocket_launch: "play_arrow",
        scale: "expand_content",
        screen_sleep: "sleep",
        screenshot_monitor: "camera",
        shared_desk: "devices_other",
        shield_lock: "shield",
        spellcheck: "check",
        storage: "hard_drive",
        storefront: "apps",
        travel_explore: "explore",
        vpn_lock: "vpn"
    })
}
