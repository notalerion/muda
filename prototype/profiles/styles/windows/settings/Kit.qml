// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import "pages"
import ".."
import "../Tint.js" as Tint

QtObject {
    id: root

    property var tokens: ({})
    property string modeOverride: ""
    property var translate: null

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
    readonly property color accent: {
        if (Qt.colorEqual(root.accentBase, "#0078d4"))
            return root.dark ? "#4cc2ff" : "#0067c0";
        const c = root.accentBase;
        return Qt.hsla(c.hslHue, c.hslSaturation, root.dark ? Math.max(c.hslLightness, 0.65) : Math.min(c.hslLightness, 0.38), 1);
    }
    readonly property color accentHover: Qt.tint(root.accent, root.dark ? "#1a000000" : "#1affffff")
    readonly property color accentPressed: Qt.tint(root.accent, root.dark ? "#33000000" : "#33ffffff")
    readonly property color accentFg: Tint.textOn(root.accent)
    function tinted(grey) {
        return Tint.tinted(grey, root.accentBase, Number(root.tokens?.tint ?? 0));
    }

    // Fluent 2 fills. They are see-through, because Mica lies below; bg is what Mica falls back to
    readonly property color bg: root.tinted(root.dark ? "#202020" : "#f3f3f3")
    // What a window is filled with, and what lies below Settings, which draws it itself
    readonly property color windowBg: Qt.alpha(root.bg, 1 - Looks.windowClear)
    readonly property color windowBase: Looks.windowClear > 0 ? "transparent" : root.bg
    readonly property color navBg: "transparent"
    readonly property color navHover: root.dark ? "#0fffffff" : "#09000000"
    readonly property color navActive: root.dark ? "#0cffffff" : "#09000000"
    readonly property color cardColor: root.dark ? "#0dffffff" : "#b3ffffff"
    readonly property color cardHover: root.dark ? "#15ffffff" : "#80f9f9f9"
    readonly property color cardPressed: root.dark ? "#08ffffff" : "#4df9f9f9"
    // On top of a card that is already drawn
    readonly property color rowHover: root.dark ? "#08ffffff" : "#06000000"
    readonly property color cardBorderColor: root.dark ? "#19000000" : "#0f000000"
    readonly property color windowBorder: root.tinted(root.dark ? "#3d3d3d" : "#d1d1d1")
    readonly property color dividerColor: root.dark ? "#15ffffff" : "#0f000000"
    readonly property color searchBg: root.dark ? "#0fffffff" : "#b3ffffff"
    // Menus float over other things and must hide them
    readonly property color flyoutBg: root.tinted(root.dark ? "#2c2c2c" : "#fcfcfc")

    readonly property color fg: root.dark ? "#ffffff" : "#1a1a1a"
    readonly property color subfg: root.dark ? "#c5c5c5" : "#5f5f5f"
    readonly property color mutedFg: root.dark ? "#9a9a9a" : "#707070"
    readonly property color sectionColor: root.dark ? "#ffffff" : "#1a1a1a"

    readonly property color inputBg: root.tinted(root.dark ? "#2a2a2a" : "#ffffff")
    readonly property color inputBorder: root.tinted(root.dark ? "#3d3d3d" : "#d6d6d6")
    readonly property color inputBottomBorder: root.dark ? "#9a9a9a" : "#868686"

    readonly property color trackBg: root.tinted(root.dark ? "#545454" : "#8a8a8a")
    readonly property color thumbOuter: root.tinted(root.dark ? "#454545" : "#ffffff")
    readonly property color thumbBorder: root.tinted(root.dark ? "#5e5e5e" : "#cccccc")
    readonly property color switchOffBg: root.tinted(root.dark ? "#202020" : "#f3f3f3")
    readonly property color switchOffBorder: root.dark ? "#9e9e9e" : "#6e6e6e"
    readonly property color switchOffKnob: root.dark ? "#d0d0d0" : "#5f5f5f"
    readonly property color closeHover: "#c42b1c"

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
        SelectRow: Qt.resolvedUrl("SelectRow.qml"),
        StepperRow: Qt.resolvedUrl("StepperRow.qml"),
        TextFieldRow: Qt.resolvedUrl("TextFieldRow.qml")
    })

    function icon(materialName: string): string {
        const name = String(materialName ?? "").trim();
        if (name === "")
            return "";
        const aliases = ({
            add: "plus",
            swipe: "touchpad",
            bluetooth_searching: "bluetooth",
            construction: "build",
            delete_forever: "delete",
            devices: "shared_desk",
            display: "monitor",
            do_not_disturb: "notifications_off",
            gaming: "games",
            headset: "headphones",
            language: "globe",
            mic_none: "mic",
            network: "wifi",
            no_sound: "volume_off",
            open_in_new: "open",
            settings_ethernet: "ethernet",
            signal_cellular_alt: "signal",
            signal_wifi_4_bar: "wifi",
            sound: "volume_up",
            wallpaper: "photo_library",
            wifi_find: "wifi"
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
}
