// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import "pages"
import ".."
import qs.pieces

QtObject {
    id: root

    property var tokens: ({})
    property var registry: null
    property string modeOverride: ""
    property var translate: null
    property var themeIcon: null

    function tr(text: string): string {
        if (typeof root.translate === "function")
            return String(root.translate(text) ?? text);
        return text;
    }

    readonly property bool dark: {
        const mode = root.modeOverride !== "" ? root.modeOverride : String(root.tokens?.mode ?? "dark");
        return mode !== "light";
    }

    // The colours Windows offers, in its order
    readonly property var accentColors: ["#ffb900", "#ff8c00", "#f7630c", "#ca5010", "#da3b01", "#ef6950", "#d13438", "#ff4343", "#e74856", "#e81123", "#ea005e", "#c30052", "#e3008c", "#bf0077", "#c239b3", "#9a0089", "#0078d4", "#0063b1", "#8e8cd8", "#6b69d6", "#8764b8", "#744da9", "#b146c2", "#881798", "#0099bc", "#2d7d9a", "#00b7c3", "#038387", "#00b294", "#018574", "#00cc6a", "#10893e", "#7a7574", "#5d5a58", "#68768a", "#515c6b", "#567c73", "#486860", "#498205", "#107c10", "#767676", "#4c4a48", "#69797e", "#4a5459", "#647c64", "#525e54", "#847545", "#7e735f"]
    readonly property color accentBase: root.tokens?.accent ?? "#0078d4"
    readonly property color accent: Looks.accentOn(root.accentBase, root.dark)
    readonly property color accentHover: Qt.tint(root.accent, root.dark ? "#1a000000" : "#1affffff")
    readonly property color accentPressed: Qt.tint(root.accent, root.dark ? "#33000000" : "#33ffffff")
    readonly property color accentFg: Tint.textOn(root.accent)
    readonly property color markColor: root.accent
    readonly property color markInk: root.accentFg
    function tinted(grey) {
        return Tint.tinted(grey, root.accentBase, Number(root.tokens?.tint ?? 0));
    }

    readonly property bool contrast: root.tokens?.contrast === true
    readonly property int ringWidth: root.contrast ? 4 : 2
    function own(name: string, usual: var): color {
        return root.contrast ? root.tokens[name] : usual;
    }

    // Fluent 2 fills. They are see-through, because Mica lies below; bg is what Mica falls back to
    readonly property color bg: root.own("bg", root.tinted(root.dark ? "#202020" : "#f3f3f3"))
    // What a window is filled with, and what lies below Settings, which draws it itself
    readonly property color windowBg: Qt.alpha(root.bg, 1 - Looks.windowClear)
    readonly property color windowBase: Looks.windowClear > 0 ? "transparent" : root.bg
    readonly property color navBg: "transparent"
    readonly property color navHover: root.own("raised", root.dark ? "#0fffffff" : "#09000000")
    readonly property color navActive: root.own("raised", root.dark ? "#0cffffff" : "#09000000")
    readonly property color cardColor: root.own("surface", root.dark ? "#0dffffff" : "#b3ffffff")
    readonly property color cardHover: root.own("raised", root.dark ? "#15ffffff" : "#80f9f9f9")
    readonly property color cardPressed: root.own("raised", root.dark ? "#08ffffff" : "#4df9f9f9")
    // On top of a card that is already drawn
    readonly property color rowHover: root.own("raised", root.dark ? "#08ffffff" : "#06000000")
    readonly property color cardBorderColor: root.own("border", root.dark ? "#19000000" : "#0f000000")
    readonly property color windowBorder: root.own("border", root.tinted(root.dark ? "#3d3d3d" : "#d1d1d1"))
    readonly property color dividerColor: root.own("border", root.dark ? "#15ffffff" : "#0f000000")
    readonly property color searchBg: root.own("surface", root.dark ? "#0fffffff" : "#b3ffffff")
    // Menus float over other things and must hide them
    readonly property color flyoutBg: root.own("surface", root.tinted(root.dark ? "#2c2c2c" : "#fcfcfc"))

    readonly property color fg: root.own("fg", root.dark ? "#ffffff" : "#1a1a1a")
    readonly property color subfg: root.own("muted", root.dark ? "#c5c5c5" : "#5f5f5f")
    readonly property color mutedFg: root.own("muted", root.dark ? "#9a9a9a" : "#707070")
    readonly property color sectionColor: root.own("fg", root.dark ? "#ffffff" : "#1a1a1a")

    readonly property color inputBg: root.own("surface", root.tinted(root.dark ? "#2a2a2a" : "#ffffff"))
    readonly property color inputBorder: root.own("border", root.tinted(root.dark ? "#3d3d3d" : "#d6d6d6"))
    readonly property color inputBottomBorder: root.own("fg", root.dark ? "#9a9a9a" : "#868686")

    readonly property color trackBg: root.own("border", root.tinted(root.dark ? "#545454" : "#8a8a8a"))
    readonly property color thumbOuter: root.own("surface", root.tinted(root.dark ? "#454545" : "#ffffff"))
    readonly property color thumbBorder: root.own("fg", root.tinted(root.dark ? "#5e5e5e" : "#cccccc"))
    readonly property color switchOffBg: root.own("bg", root.tinted(root.dark ? "#202020" : "#f3f3f3"))
    readonly property color switchOffBorder: root.own("fg", root.dark ? "#9e9e9e" : "#6e6e6e")
    readonly property color switchOffKnob: root.own("fg", root.dark ? "#d0d0d0" : "#5f5f5f")
    readonly property color closeHover: "#c42b1c"
    readonly property color danger: root.dark ? "#ff99a4" : "#c42b1c"
    readonly property color caution: root.dark ? "#fce100" : "#9d5d00"
    readonly property color tile: root.own("raised", root.tinted(root.dark ? "#3a3a3a" : "#e6e6e6"))

    readonly property string fontFamily: {
        const families = Qt.fontFamilies();
        const preferred = [
            "Segoe UI Variable",
            "Segoe UI Variable Text",
            "Segoe UI",
            String(root.tokens?.fontFamily ?? ""),
            "Selawik",
            "Noto Sans"
        ];
        for (let i = 0; i < preferred.length; i++) {
            const f = preferred[i].trim();
            if (f !== "" && families.includes(f))
                return f;
        }
        return "Noto Sans";
    }

    // Layout metrics consumed by shell/modules/nexus/common/*
    readonly property bool foldingGroups: true
    readonly property bool bareHead: true
    readonly property int insetWords: 58
    readonly property bool phoneBesideStart: true
    readonly property int fontColumns: 3
    readonly property var barClock: ["seconds", "weekday", "dateForm", "secondZone"]
    readonly property int clockPlaces: 99
    readonly property var launcherWords: ({
            title: root.tr("Start menu"),
            pin: root.tr("Pin to Start"),
            pinAbout: "",
            hide: root.tr("Hide in the list of all apps"),
            hideAbout: ""
        })
    readonly property int cardRadius: 4
    readonly property int groupedRadius: 4
    readonly property int cardBorderWidth: 1
    readonly property int navWidth: 312
    readonly property int maxContentWidth: 1000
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
        StateHead: Qt.resolvedUrl("StateHead.qml"),
        Headline: Qt.resolvedUrl("Headline.qml"),
        LevelRow: Qt.resolvedUrl("LevelRow.qml"),
        LevelBar: Qt.resolvedUrl("LevelBar.qml"),
        GraphRow: Qt.resolvedUrl("GraphRow.qml"),
        SelectRow: Qt.resolvedUrl("SelectRow.qml"),
        StepperRow: Qt.resolvedUrl("StepperRow.qml"),
        TextFieldRow: Qt.resolvedUrl("TextFieldRow.qml"),
        FormButtons: Qt.resolvedUrl("FormButtons.qml")
    })

    function icon(materialName: string): string {
        const name = String(materialName ?? "").trim();
        if (name === "")
            return "";
        const aliases = ({
            add: "plus",
            add_link: "link_add",
            admin_panel_settings: "shield",
            arrow_upward: "chevron_up",
            article: "draft",
            auto_awesome: "startup",
            backup: "cloud_backup",
            battery_full: "battery",
            block: "close",
            bluetooth_searching: "bluetooth",
            ios_share: "share",
            brightness_6: "brightness",
            bug_report: "error",
            build_circle: "build",
            chat: "mail",
            check_box_outline_blank: "storage",
            check_circle: "check",
            checklist: "file_check",
            cleaning_services: "broom",
            construction: "build",
            content_copy: "clipboard",
            dark_mode: "night_light",
            delete_forever: "delete",
            create_new_folder: "folder",
            deployed_code: "apps",
            description: "draft",
            desktop_windows: "monitor",
            developer_board: "memory",
            device_thermostat: "temperature",
            devices: "shared_desk",
            difference: "file_check",
            display: "monitor",
            do_not_disturb: "notifications_off",
            emergency_home: "power",
            expand_less: "chevron_up",
            expand_more: "chevron_down",
            fact_check: "file_check",
            file_copy: "folder_copy",
            folder_open: "folder",
            format_bold: "text_size",
            format_size: "text_size",
            front_hand: "priority_high",
            gaming: "games",
            gradient: "palette",
            hard_drive: "storage",
            headset: "headphones",
            help: "info",
            hotel: "wifi",
            hourglass_top: "schedule",
            keyboard_arrow_down: "chevron_down",
            keyboard_arrow_up: "chevron_up",
            keyboard_command_key: "keyboard",
            language: "globe",
            list: "menu",
            location_on: "bookmark",
            logout: "open",
            mic_none: "mic",
            mode_fan: "speed",
            network: "wifi",
            network_wifi: "wifi",
            network_wifi_1_bar: "wifi",
            network_wifi_2_bar: "wifi",
            network_wifi_3_bar: "wifi",
            new_releases: "update",
            no_sound: "volume_off",
            open_in_new: "open",
            outgoing_mail: "send",
            person_add: "people_add",
            photo_camera: "camera",
            print: "printer",
            public: "globe",
            redeem: "add_circle",
            refresh: "refresh_rate",
            remove_moderator: "lock_open",
            restart_alt: "update",
            restore_page: "history",
            school: "home",
            screen_share: "monitor",
            security_key: "key",
            settings_backup_restore: "history",
            settings_ethernet: "ethernet",
            shield_lock: "lock",
            signal_cellular_alt: "signal",
            signal_wifi_0_bar: "wifi",
            signal_wifi_4_bar: "wifi",
            signal_wifi_off: "wifi",
            sound: "volume_up",
            spellcheck: "edit",
            sports_esports: "games",
            stadia_controller: "games",
            stop: "close",
            swap_horiz: "shuffle",
            swap_vert: "shuffle",
            swipe: "touchpad",
            sync: "update",
            text_fields: "text_size",
            timer: "schedule",
            timer_off: "schedule",
            translate: "globe",
            travel_explore: "search",
            undo: "history",
            verified: "check",
            visibility: "eye",
            visibility_off: "eye",
            vpn_key: "vpn",
            vpn_key_off: "link_off",
            vpn_lock: "vpn",
            wallpaper: "photo_library",
            warning: "priority_high",
            waving_hand: "startup",
            wifi_find: "wifi",
            wifi_tethering: "hotspot",
            work: "home",
            zoom_in: "search"
        });
        // SettingsIcon draws nothing for a name it does not know
        return aliases[name] ?? name;
    }

    // Pages, their order, names and parents: pages/PageTable.qml
    readonly property PageTable table: PageTable {
        kit: root
    }

    function navPages(rawPages: var): var {
        return root.table.navPages(rawPages);
    }

    function pageBreadcrumb(idx: int): string {
        return root.table.pageBreadcrumb(idx);
    }

    function pageTitle(idx: int, rawTitle: string): string {
        return root.table.pageTitle(idx, rawTitle);
    }

    // ---- Pictures: the owner's private import (modules/windows-icons) or the free set in nav/ ----
    readonly property string privatePictures: {
        const data = String(Quickshell.env("XDG_DATA_HOME") || "") || `${Quickshell.env("HOME")}/.local/share`;
        return `${data}/muda/private/windows-icons/settings`;
    }
    // Those of pictureFiles that the import has: { name: url }. Filled by the engine (SettingsKit.qml)
    property var privateFiles: ({})
    readonly property var navNames: ["home", "system", "bluetooth", "network", "personalization", "apps", "accounts", "time-language", "gaming", "accessibility", "privacy", "update"]
    readonly property var deviceNames: ["bluetooth", "camera", "computer", "drive", "earbuds", "gamepad", "headphones", "headset", "keyboard", "keyboard-mouse", "laptop", "microphone", "monitor", "mouse", "pen-tablet", "phone", "printer", "router", "speaker", "speaker-bluetooth", "speaker-usb", "tablet", "touchpad", "usb", "watch", "webcam"]

    readonly property var pictureFiles: [...root.navNames.map(n => `nav/${n}-40.png`), ...root.deviceNames.map(n => `devices/${n}-96.png`)]

    // Coloured picture of a page of the navigation; "" when there is none
    function navPicture(name: string): string {
        const key = ({ time: "time-language", updates: "update" })[name] ?? name;
        if (!root.navNames.includes(key))
            return "";
        return root.privateFiles[`nav/${key}-40.png`] ?? Qt.resolvedUrl(`nav/${key}.svg`).toString();
    }

    // Picture of a device such as "headphones" or "mouse", 96 px; "" without the private import
    function devicePicture(name: string): string {
        return root.privateFiles[`devices/${name}-96.png`] ?? "";
    }

    readonly property var deviceMarks: [
        [/headset|hands-free/, "headset", "audio-headset"],
        [/headphone|earphone/, "headphones", "audio-headphones"],
        [/buds|airpods/, "earbuds", "audio-headphones"],
        [/webcam|camera/, "webcam", "camera-web"],
        [/microphone/, "microphone", "audio-input-microphone"],
        [/gaming|gamepad|controller/, "gamepad", "input-gaming"],
        [/keyboard/, "keyboard", "input-keyboard"],
        [/mouse/, "mouse", "input-mouse"],
        [/tablet/, "pen-tablet", "input-tablet"],
        [/phone/, "phone", "phone"],
        [/printer/, "printer", "printer"],
        [/hdmi|displayport|monitor|video-display/, "monitor", "video-display"],
        [/ethernet/, "computer", "network-wired"],
        [/router/, "router", ""],
        [/computer|laptop/, "computer", "computer"],
        [/bluez.*speaker|audio-card/, "speaker-bluetooth", "audio-speakers"],
        [/usb.*speaker/, "speaker-usb", "audio-speakers"],
        [/speaker/, "speaker", "audio-speakers"]
    ]

    function devicePictureOf(text: string, other: string): string {
        const find = words => root.deviceMarks.find(k => k[0].test(words.toLowerCase()));
        const kind = find(text) ?? find(other);
        return kind ? root.devicePicture(kind[1]) || (kind[2] && String(root.themeIcon?.(kind[2]) ?? "")) : "";
    }
}
