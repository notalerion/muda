// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common
import qs.services
import "styles"

// S2: Standard Nexus settings page for choosing, mixing, colouring, and saving styles.
// Uses only core Nexus controls + SettingsKit tokens so it renders natively in every style
// (default, windows, nothing) without knowing or branching on style names.
PageBase {
    id: root

    title: Tr.tr("Styles")

    property string draftBase: ""
    property string draftName: ""
    property string draftMode: "dark"
    property string draftAccent: "#8aadf4"
    property string draftBg: "#181926"
    property string draftSurface: "#24273a"
    property string draftFg: "#cad3f5"
    property string draftMuted: "#6e738d"
    property string draftBorder: "#363a4f"
    property var draftSlots: ({})
    property bool replaceConfirmed: false

    onDraftNameChanged: root.replaceConfirmed = false

    readonly property StylesBridge bridge: StylesBridge {
        id: bridge

        onCatalogUpdated: {
            if (root.draftBase === "" || !bridge.findProfile(root.draftBase)) {
                const preferred = bridge.activeProfile !== "" ? bridge.activeProfile : "default";
                const prof = bridge.findProfile(preferred) ?? root.validProfiles[0];
                if (prof)
                    root.loadDraftFromProfile(prof.name);
            }
        }

        onSaved: root.replaceConfirmed = false
    }

    readonly property var validProfiles: {
        const out = [];
        for (let i = 0; i < bridge.profiles.length; i++) {
            if (bridge.profiles[i].state !== "broken")
                out.push(bridge.profiles[i]);
        }
        return out;
    }

    readonly property var baseProfileObj: bridge.findProfile(root.draftBase)
    readonly property var baseTokens: root.baseProfileObj?.tokens ?? ({})
    readonly property var baseSlots: root.baseProfileObj?.slots ?? ({})

    readonly property var changedPartLabels: {
        const out = [];
        const keys = bridge.slotNames;
        for (let i = 0; i < keys.length; i++) {
            const slot = keys[i];
            const picked = root.draftSlots[slot];
            const inherited = root.baseSlots[slot] ?? "";
            if (picked && picked !== "" && picked !== inherited)
                out.push(`${slot}: ${picked}`);
        }
        return out;
    }

    readonly property int colourOverrideCount: {
        let count = 0;
        const pairs = [
            ["accent", root.draftAccent],
            ["bg", root.draftBg],
            ["surface", root.draftSurface],
            ["fg", root.draftFg],
            ["border", root.draftBorder]
        ];
        for (let i = 0; i < pairs.length; i++) {
            const key = pairs[i][0];
            const val = String(pairs[i][1] || "").trim().toLowerCase();
            const baseVal = String(root.baseTokens[key] || "").trim().toLowerCase();
            if (val !== "" && val !== baseVal)
                count += 1;
        }
        return count;
    }

    readonly property string trimmedDraftName: root.draftName.trim()
    readonly property bool draftNameIsReserved: bridge.isReservedName(root.trimmedDraftName)
    readonly property bool draftNameIsShipped: bridge.isShippedName(root.trimmedDraftName)
    readonly property bool draftNameReplacesExisting: bridge.isExistingUserStyle(root.trimmedDraftName)
    readonly property bool draftNameValid: /^[a-zA-Z0-9_-]+$/.test(root.trimmedDraftName)
        && !root.draftNameIsReserved
        && !root.draftNameIsShipped
        && root.trimmedDraftName !== root.draftBase
    readonly property bool draftColoursValid: isValidHex(root.draftAccent)
        && isValidHex(root.draftBg)
        && isValidHex(root.draftSurface)
        && isValidHex(root.draftFg)
        && isValidHex(root.draftBorder)
    readonly property bool canSave: root.draftNameValid
        && root.draftColoursValid
        && root.draftBase !== ""
        && (!root.draftNameReplacesExisting || root.replaceConfirmed)
        && !bridge.busy

    function isValidHex(val: string): bool {
        return /^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(String(val ?? "").trim());
    }

    function safeColor(val: string, fallback: color): color {
        return isValidHex(val) ? String(val).trim() : fallback;
    }

    function loadDraftFromProfile(name: string): void {
        const prof = bridge.findProfile(name);
        if (!prof || prof.state === "broken")
            return;
        root.draftBase = prof.name;
        root.draftMode = String(prof.mode || "dark");
        const t = prof.tokens ?? ({});
        root.draftAccent = String(t.accent || "#8aadf4");
        root.draftBg = String(t.bg || (root.draftMode === "light" ? "#f3f3f3" : "#181926"));
        root.draftSurface = String(t.surface || (root.draftMode === "light" ? "#ffffff" : "#24273a"));
        root.draftFg = String(t.fg || (root.draftMode === "light" ? "#1a1a1a" : "#cad3f5"));
        root.draftMuted = String(t.muted || (root.draftMode === "light" ? "#707070" : "#6e738d"));
        root.draftBorder = String(t.border || "#363a4f");
        root.draftSlots = ({});
    }

    function setDraftSlot(slot: string, impl: string): void {
        const next = Object.assign({}, root.draftSlots);
        const inherited = root.baseSlots[slot] ?? "";
        if (!impl || impl === "" || impl === inherited)
            delete next[slot];
        else
            next[slot] = impl;
        root.draftSlots = next;
    }

    function buildDraftTokens(): var {
        return {
            accent: root.draftAccent.trim().toLowerCase(),
            bg: root.draftBg.trim().toLowerCase(),
            surface: root.draftSurface.trim().toLowerCase(),
            fg: root.draftFg.trim().toLowerCase(),
            muted: root.draftMuted.trim().toLowerCase(),
            border: root.draftBorder.trim().toLowerCase()
        };
    }

    function saveDraft(applyAfter: bool): void {
        if (!root.canSave)
            return;
        bridge.saveCustomStyle(
            root.trimmedDraftName,
            root.draftBase,
            root.draftMode,
            root.buildDraftTokens(),
            root.draftSlots,
            applyAfter
        );
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        // Feedback banner when a switch/save/error occurs
        InfoRow {
            visible: bridge.statusMessage !== ""
            first: true
            last: true
            icon: bridge.statusIsError ? "priority_high" : "check"
            label: bridge.statusIsError ? Tr.tr("Action failed") : Tr.tr("Status")
            subtext: bridge.statusMessage
            value: ""
        }

        // Section 1: Available styles (with live mini-previews & broken reasons)
        SectionHeader {
            first: bridge.statusMessage === ""
            text: Tr.tr("Styles")
        }

        Repeater {
            id: stylesRepeater

            model: bridge.profiles

            delegate: StylePreviewCard {
                required property var modelData
                required property int index

                first: index === 0
                last: false
                profileData: modelData
                isActive: (bridge.activeProfile || "default") === modelData.name
                isBase: root.draftBase === modelData.name

                onActivateRequested: name => {
                    bridge.switchTo(name);
                }
                onMixRequested: name => {
                    root.loadDraftFromProfile(name);
                }
            }
        }

        ToggleRow {
            first: bridge.profiles.length === 0
            text: Tr.tr("Dark appearance")
            subtext: bridge.activeProfile !== ""
                ? Tr.tr("Applies to the active style (%1)").arg(bridge.activeProfile)
                : Tr.tr("Select a style above to switch dark or light appearance")
            enabled: bridge.activeProfile !== ""
            checked: bridge.activeMode === "dark"
            onToggled: bridge.setMode(checked ? "dark" : "light")
        }

        RowButton {
            last: true
            icon: "update"
            text: Tr.tr("Refresh styles")
            subtext: bridge.userProfilesDir !== ""
                ? Tr.tr("Rescan shipped and user styles (%1)").arg(bridge.userProfilesDir)
                : Tr.tr("Rescan shipped and user styles")
            disabled: bridge.busy
            onClicked: bridge.refresh()
        }

        // What the user arranged, one for each style
        SectionHeader {
            text: Tr.tr("Setups")
        }
        Loader {
            Layout.fillWidth: true
            source: SettingsKit.services?.setups?.picker ?? ""
            onLoaded: {
                item.services = SettingsKit.services;
                item.tr = text => Tr.tr(text);
                item.radius = 16;
                item.fg = Qt.binding(() => Colours.palette.onSurface);
                item.sub = Qt.binding(() => Colours.palette.onSurfaceVariant);
                item.tile = Qt.binding(() => Colours.tPalette.surfaceContainer);
                item.line = Qt.binding(() => Colours.palette.outlineVariant);
                item.accent = Qt.binding(() => SettingsKit.active && SettingsKit.tokens?.accent ? SettingsKit.tokens.accent : Colours.palette.primary);
                item.face = Qt.binding(() => Tokens.font.body.small.family);
            }
        }

        // Section 2: Mix & customise (base style + live draft preview)
        SectionHeader {
            text: Tr.tr("Mix & customise")
        }

        LiveMixPreview {
            first: true
            baseName: root.draftBase
            draftName: root.draftName
            draftMode: root.draftMode
            previewBg: root.safeColor(root.draftBg, "#181926")
            previewSurface: root.safeColor(root.draftSurface, "#24273a")
            previewFg: root.safeColor(root.draftFg, "#cad3f5")
            previewMuted: root.safeColor(root.draftMuted, "#6e738d")
            previewAccent: root.safeColor(root.draftAccent, "#8aadf4")
            previewBorder: root.safeColor(root.draftBorder, "#363a4f")
            changedParts: root.changedPartLabels

            onAccentPicked: hex => {
                root.draftAccent = hex;
            }
        }

        SelectRow {
            id: baseSelectRow

            label: Tr.tr("Base style (extends)")
            subtext: Tr.tr("New style inherits all unedited parts and colours from this style")
            menuItems: baseVariants.instances
            active: baseVariants.instances.find(i => i.value === root.draftBase) ?? null
            fallbackText: root.draftBase || Tr.tr("Choose base")
            onSelected: item => {
                if (item && item.value)
                    root.loadDraftFromProfile(String(item.value));
            }

            Variants {
                id: baseVariants

                model: root.validProfiles

                MenuItem {
                    required property var modelData

                    text: String(modelData.label ?? modelData.name)
                    value: String(modelData.name)
                }
            }
        }

        ToggleRow {
            last: true
            text: Tr.tr("Start in dark mode")
            subtext: Tr.tr("Default appearance saved in the new style")
            checked: root.draftMode === "dark"
            onToggled: root.draftMode = checked ? "dark" : "light"
        }

        // Section 3: Colours
        SectionHeader {
            text: Tr.tr("Colours")
        }

        TextFieldRow {
            first: true
            label: Tr.tr("Accent colour")
            subtext: Tr.tr("Highlights, active controls and focus rings")
            value: root.draftAccent
            placeholderText: "#0078d4"
            errorText: Tr.tr("Use a hex colour such as #0078d4")
            smallField: true
            validate: v => root.isValidHex(v)
            onValueEdited: v => root.draftAccent = v
            onEditingFinished: v => root.draftAccent = v.trim()
        }

        TextFieldRow {
            label: Tr.tr("Background colour")
            subtext: Tr.tr("Main backdrop colour token")
            value: root.draftBg
            placeholderText: "#202020"
            errorText: Tr.tr("Use a hex colour such as #202020")
            smallField: true
            validate: v => root.isValidHex(v)
            onValueEdited: v => root.draftBg = v
            onEditingFinished: v => root.draftBg = v.trim()
        }

        TextFieldRow {
            label: Tr.tr("Surface colour")
            subtext: Tr.tr("Panels, bars and cards")
            value: root.draftSurface
            placeholderText: "#2d2d2d"
            errorText: Tr.tr("Use a hex colour such as #2d2d2d")
            smallField: true
            validate: v => root.isValidHex(v)
            onValueEdited: v => root.draftSurface = v
            onEditingFinished: v => root.draftSurface = v.trim()
        }

        TextFieldRow {
            label: Tr.tr("Foreground colour")
            subtext: Tr.tr("Primary text and icons")
            value: root.draftFg
            placeholderText: "#f3f3f3"
            errorText: Tr.tr("Use a hex colour such as #f3f3f3")
            smallField: true
            validate: v => root.isValidHex(v)
            onValueEdited: v => root.draftFg = v
            onEditingFinished: v => root.draftFg = v.trim()
        }

        TextFieldRow {
            last: true
            label: Tr.tr("Border colour")
            subtext: Tr.tr("Dividers and panel outlines")
            value: root.draftBorder
            placeholderText: "#3a3a3a"
            errorText: Tr.tr("Use a hex colour such as #3a3a3a")
            smallField: true
            validate: v => root.isValidHex(v)
            onValueEdited: v => root.draftBorder = v
            onEditingFinished: v => root.draftBorder = v.trim()
        }

        // Section 4: Take single parts from another style (dynamic slot mixer)
        SectionHeader {
            text: Tr.tr("Parts")
        }

        Repeater {
            id: slotMixerRepeater

            model: bridge.slotNames

            delegate: SelectRow {
                id: slotRow

                required property string modelData
                required property int index

                readonly property string slotKey: slotRow.modelData
                readonly property string inheritedImpl: String(root.baseSlots[slotRow.slotKey] ?? "")
                readonly property string pickedImpl: String(root.draftSlots[slotRow.slotKey] ?? "")
                readonly property var availableImpls: bridge.slotsCatalog[slotRow.slotKey] ?? []

                first: slotRow.index === 0
                last: slotRow.index === bridge.slotNames.length - 1
                label: bridge.formatSlotName(slotRow.slotKey)
                subtext: slotRow.pickedImpl !== ""
                    ? Tr.tr("Using %1 (overrides %2)").arg(slotRow.pickedImpl).arg(slotRow.inheritedImpl || "default")
                    : Tr.tr("Inherited from %1 (%2)").arg(root.draftBase || "default").arg(slotRow.inheritedImpl || "default")
                menuItems: [inheritOption, ...implVariants.instances]
                active: slotRow.pickedImpl === ""
                    ? inheritOption
                    : (implVariants.instances.find(i => i.value === slotRow.pickedImpl) ?? inheritOption)
                fallbackText: slotRow.pickedImpl || slotRow.inheritedImpl || Tr.tr("Inherit")
                onSelected: item => {
                    if (!item)
                        return;
                    root.setDraftSlot(slotRow.slotKey, String(item.value ?? ""));
                }

                MenuItem {
                    id: inheritOption

                    text: slotRow.inheritedImpl !== ""
                        ? Tr.tr("Inherit (%1)").arg(slotRow.inheritedImpl)
                        : Tr.tr("Inherit")
                    value: ""
                }

                Variants {
                    id: implVariants

                    model: slotRow.availableImpls

                    MenuItem {
                        required property string modelData

                        text: modelData
                        value: modelData
                    }
                }
            }
        }

        // Section 5: Save as own style with `extends`
        SectionHeader {
            text: Tr.tr("Save as own style")
        }

        TextFieldRow {
            first: true
            label: Tr.tr("Style name")
            subtext: {
                if (root.draftNameIsReserved)
                    return Tr.tr("\"none\" is reserved for plain Caelestia; choose another name");
                if (root.draftNameIsShipped)
                    return Tr.tr("Built-in style names cannot be overwritten; choose a new name");
                if (root.trimmedDraftName !== "" && root.trimmedDraftName === root.draftBase)
                    return Tr.tr("Choose a different name from the base style");
                if (root.draftNameReplacesExisting)
                    return Tr.tr("Replaces your style %1 (only colours and parts on this page are kept)").arg(root.trimmedDraftName);
                return Tr.tr("Saved as a user profile without touching shipped styles");
            }
            value: root.draftName
            placeholderText: Tr.tr("my-style")
            errorText: {
                if (root.draftNameIsReserved)
                    return Tr.tr("\"none\" is reserved; choose another name");
                if (root.draftNameIsShipped)
                    return Tr.tr("Choose a different name from built-in styles");
                return Tr.tr("Use letters, numbers, hyphens or underscores");
            }
            maximumLength: 64
            validate: v => {
                const s = String(v ?? "").trim();
                return s === ""
                    || (/^[a-zA-Z0-9_-]+$/.test(s)
                        && !bridge.isReservedName(s)
                        && !bridge.isShippedName(s)
                        && s !== root.draftBase);
            }
            onValueEdited: v => root.draftName = v
            onEditingFinished: v => root.draftName = v.trim()
        }

        InfoRow {
            visible: root.draftNameReplacesExisting && root.draftNameValid
            icon: "priority_high"
            label: Tr.tr("Replaces your style %1").arg(root.trimmedDraftName)
            subtext: Tr.tr("Only colours and parts on this page are saved; any extra settings in that file will be dropped")
            value: ""
        }

        ToggleRow {
            visible: root.draftNameReplacesExisting && root.draftNameValid
            text: Tr.tr("Confirm replacing %1").arg(root.trimmedDraftName)
            subtext: Tr.tr("Required before overwriting an existing user style")
            checked: root.replaceConfirmed
            onToggled: root.replaceConfirmed = checked
        }

        InfoRow {
            icon: "tune"
            label: Tr.tr("Summary")
            subtext: Tr.tr("Extends \"%1\" · %2 part change(s) · %3 colour change(s)")
                .arg(root.draftBase || "default")
                .arg(root.changedPartLabels.length)
                .arg(root.colourOverrideCount)
            value: root.draftMode === "light" ? Tr.tr("Light") : Tr.tr("Dark")
        }

        RowButton {
            icon: "check"
            text: Tr.tr("Save & apply")
            subtext: Tr.tr("Save to your styles folder and switch to it now")
            disabled: !root.canSave
            onClicked: root.saveDraft(true)
        }

        RowButton {
            icon: "add_circle"
            text: Tr.tr("Save style")
            subtext: Tr.tr("Save to your styles folder without switching")
            disabled: !root.canSave
            onClicked: root.saveDraft(false)
        }

        RowButton {
            last: true
            icon: "delete"
            text: Tr.tr("Reset changes")
            subtext: Tr.tr("Discard unsaved part and colour edits")
            disabled: root.changedPartLabels.length === 0 && root.colourOverrideCount === 0
            onClicked: root.loadDraftFromProfile(root.draftBase)
        }
    }
}
