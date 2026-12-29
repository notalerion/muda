// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.modules.nexus
import qs.services

// Bridges StylesPage strictly to ProfileHost (InternalIpc target "profile") and S3 ProfileManager.
// All profile discovery, slot discovery, switching (choose), and user-profile saves go through
// ProfileManager — zero duplicate profile rules or direct file writes here.
QtObject {
    id: root

    property var profiles: []
    property var slotsCatalog: ({})
    property var slotNames: []
    property string activeProfile: ""
    property string activeMode: "dark"
    property string switchState: "idle"
    property bool sessionLocked: false
    property string statusMessage: ""
    property bool statusIsError: false
    property string userProfilesDir: ""
    readonly property bool busy: false

    property var _surfaceCache: ({})
    property int _initRetries: 0

    signal catalogUpdated
    signal saved(name: string, applied: bool)

    readonly property Connections _kitSync: Connections {
        target: SettingsKit

        function onActiveStyleChanged(): void {
            root.syncStatusFromHost();
        }

        function onTokensChanged(): void {
            root.syncStatusFromHost();
        }
    }

    // Bounded startup retry while ProfileManager's async FolderListModel / partFinder settle.
    // Stops immediately once profiles and slots are populated (zero idle wakeups).
    readonly property Timer _initRetryTimer: Timer {
        interval: 250
        repeat: false
        onTriggered: {
            if (root._initRetries < 6 && (root.profiles.length === 0 || root.slotNames.length === 0)) {
                root._initRetries += 1;
                root.refresh();
            }
        }
    }

    function profileHandler(): var {
        return InternalIpc.registry.get("profile") ?? null;
    }

    function resolveShippedRoot(): string {
        const envRoot = String(Quickshell.env("MUDA_PROFILES_ROOT") || "").trim();
        if (envRoot !== "")
            return envRoot.replace(/\/+$/, "");
        return Quickshell.shellPath("../prototype/profiles").replace(/\/+$/, "");
    }

    function resolveUserProfilesDir(): string {
        const explicitDir = String(Quickshell.env("MUDA_PROFILES_DIR") || "").trim();
        if (explicitDir !== "")
            return explicitDir.replace(/\/+$/, "");
        const userRoot = String(Quickshell.env("MUDA_USER_DIR") || "").trim();
        if (userRoot !== "")
            return `${userRoot.replace(/\/+$/, "")}/profiles`;
        const xdg = String(Quickshell.env("XDG_CONFIG_HOME") || "").trim();
        if (xdg !== "")
            return `${xdg.replace(/\/+$/, "")}/muda/profiles`;
        const home = String(Quickshell.env("HOME") || "").trim();
        return home !== "" ? `${home.replace(/\/+$/, "")}/.config/muda/profiles` : "";
    }

    function resolveUserSlotsDir(): string {
        const userRoot = String(Quickshell.env("MUDA_USER_DIR") || "").trim();
        if (userRoot !== "")
            return `${userRoot.replace(/\/+$/, "")}/slots`;
        const xdg = String(Quickshell.env("XDG_CONFIG_HOME") || "").trim();
        if (xdg !== "")
            return `${xdg.replace(/\/+$/, "")}/muda/slots`;
        const home = String(Quickshell.env("HOME") || "").trim();
        return home !== "" ? `${home.replace(/\/+$/, "")}/.config/muda/slots` : "";
    }

    function normalizeSlots(rawSlots: var): var {
        const out = ({});
        if (!rawSlots || typeof rawSlots !== "object")
            return out;
        const keys = Object.keys(rawSlots);
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            const v = rawSlots[k];
            if (typeof v === "string" && v !== "")
                out[k] = v;
            else if (v && typeof v === "object" && typeof v.impl === "string" && v.impl !== "")
                out[k] = v.impl;
        }
        return out;
    }

    function syncStatusFromHost(): void {
        const handler = root.profileHandler();
        if (!handler || typeof handler.status !== "function")
            return;
        try {
            const st = JSON.parse(String(handler.status() || "{}"));
            root.activeProfile = String(st.profile ?? "");
            const kitMode = (SettingsKit.active && SettingsKit.tokens) ? String(SettingsKit.tokens.mode ?? "") : "";
            const hostMode = String(st.mode ?? "");
            if (kitMode === "dark" || kitMode === "light")
                root.activeMode = kitMode;
            else if (hostMode === "dark" || hostMode === "light")
                root.activeMode = hostMode;
            root.switchState = String(st.state ?? "idle");
            root.sessionLocked = Boolean(st.locked);
        } catch (e) {}
    }

    // Cached QML component check so broken Surface.qml parts are excluded from part pickers.
    function checkSurfaceQml(filePath: string): var {
        const key = String(filePath || "");
        if (key === "")
            return { ok: true, error: "" };
        if (root._surfaceCache[key] !== undefined)
            return root._surfaceCache[key];

        let result = { ok: true, error: "" };
        try {
            const comp = Qt.createComponent(`file://${key}`, Component.PreferSynchronous);
            if (comp.status === Component.Error) {
                const err = comp.errorString().trim();
                if (!err.includes("No such file") && !err.includes("File not found"))
                    result = { ok: false, error: err || "QML compile error" };
            }
            comp.destroy();
        } catch (e) {
            result = { ok: false, error: String(e) };
        }
        root._surfaceCache[key] = result;
        return result;
    }

    function checkImplSurface(slot: string, impl: string): bool {
        const candidates = [];
        const userSlots = root.resolveUserSlotsDir();
        if (userSlots !== "")
            candidates.push(`${userSlots}/${slot}/${impl}/Surface.qml`);
        const shippedRoot = root.resolveShippedRoot();
        if (shippedRoot !== "")
            candidates.push(`${shippedRoot}/slots/${slot}/${impl}/Surface.qml`);

        for (let i = 0; i < candidates.length; i++) {
            const res = root.checkSurfaceQml(candidates[i]);
            if (!res.ok)
                return false;
        }
        return true;
    }

    function sortProfiles(list: var): var {
        return list.slice().sort((a, b) => {
            const ab = a.state === "broken" ? 1 : 0;
            const bb = b.state === "broken" ? 1 : 0;
            if (ab !== bb)
                return ab - bb;
            const ad = a.name === "default" ? 0 : 1;
            const bd = b.name === "default" ? 0 : 1;
            if (ad !== bd)
                return ad - bd;
            if (a.source !== b.source)
                return a.source === "shipped" ? -1 : 1;
            return String(a.name).localeCompare(String(b.name));
        });
    }

    function applyCatalog(rawProfiles: var, rawSlots: var): void {
        const list = Array.isArray(rawProfiles) ? rawProfiles : [];
        const normalizedProfiles = [];

        for (let i = 0; i < list.length; i++) {
            const raw = list[i];
            if (!raw || typeof raw !== "object")
                continue;
            normalizedProfiles.push({
                name: String(raw.name ?? ""),
                label: String(raw.label ?? raw.name ?? ""),
                source: String(raw.source ?? "shipped"),
                state: String(raw.state ?? "ok"),
                error: String(raw.error ?? ""),
                extends: String(raw.extends ?? ""),
                mode: String(raw.mode || "dark"),
                tokens: (raw.tokens && typeof raw.tokens === "object") ? raw.tokens : ({}),
                slots: root.normalizeSlots(raw.slots),
                current: Boolean(raw.current)
            });
        }

        const slotMap = (rawSlots && typeof rawSlots === "object") ? rawSlots : ({});
        const cleanSlots = ({});
        const slotKeys = Object.keys(slotMap).sort();
        for (let i = 0; i < slotKeys.length; i++) {
            const slot = slotKeys[i];
            const entries = Array.isArray(slotMap[slot]) ? slotMap[slot] : [];
            const validImpls = [];
            for (let j = 0; j < entries.length; j++) {
                const impl = String(entries[j] ?? "").trim();
                if (impl !== "" && root.checkImplSurface(slot, impl))
                    validImpls.push(impl);
            }
            if (validImpls.length > 0)
                cleanSlots[slot] = validImpls;
        }

        root.profiles = root.sortProfiles(normalizedProfiles);
        root.slotsCatalog = cleanSlots;
        root.slotNames = Object.keys(cleanSlots).sort();

        if ((root.profiles.length === 0 || root.slotNames.length === 0) && root._initRetries < 6)
            root._initRetryTimer.restart();

        root.catalogUpdated();
    }

    function refresh(): void {
        root.syncStatusFromHost();
        root._surfaceCache = ({});
        root.userProfilesDir = root.resolveUserProfilesDir();

        const handler = root.profileHandler();
        if (!handler || typeof handler.list !== "function" || typeof handler.listSlots !== "function") {
            root.statusIsError = true;
            root.statusMessage = "Profile manager is unavailable";
            return;
        }

        try {
            const listParsed = JSON.parse(String(handler.list() || "[]"));
            const slotsParsed = JSON.parse(String(handler.listSlots() || "{}"));
            root.applyCatalog(listParsed, slotsParsed);
        } catch (e) {
            root.statusIsError = true;
            root.statusMessage = `Failed to load styles: ${e}`;
        }
    }

    function findProfile(name: string): var {
        for (let i = 0; i < root.profiles.length; i++) {
            if (root.profiles[i].name === name)
                return root.profiles[i];
        }
        return null;
    }

    function isShippedName(name: string): bool {
        const clean = String(name ?? "").trim();
        if (clean === "")
            return false;
        const prof = root.findProfile(clean);
        return Boolean(prof && prof.source === "shipped");
    }

    function isExistingUserStyle(name: string): bool {
        const clean = String(name ?? "").trim();
        if (clean === "")
            return false;
        const prof = root.findProfile(clean);
        return Boolean(prof && prof.source === "user");
    }

    function isReservedName(name: string): bool {
        return String(name ?? "").trim().toLowerCase() === "none";
    }

    function switchTo(name: string): bool {
        const clean = String(name ?? "").trim();
        if (clean !== "" && clean !== "none") {
            const prof = root.findProfile(clean);
            if (prof && prof.state === "broken") {
                root.statusIsError = true;
                root.statusMessage = prof.error || `Style "${clean}" is broken and cannot be activated`;
                return false;
            }
        }

        const handler = root.profileHandler();
        if (!handler || typeof handler.switchTo !== "function") {
            root.statusIsError = true;
            root.statusMessage = "Profile manager is unavailable";
            return false;
        }

        let res = ({});
        try {
            res = JSON.parse(String(handler.switchTo(clean) || "{}"));
        } catch (e) {
            res = { ok: false, error: String(e) };
        }

        root.syncStatusFromHost();
        if (res.ok) {
            root.statusIsError = false;
            root.statusMessage = (clean === "" || clean === "none")
                ? "Switched to plain Caelestia"
                : `Switched to "${clean}"`;
            return true;
        }

        root.statusIsError = true;
        root.statusMessage = String(res.error || `Failed to switch to "${clean}"`);
        return false;
    }

    function setMode(nextMode: string): bool {
        const clean = String(nextMode ?? "").trim();
        if (clean !== "dark" && clean !== "light")
            return false;
        const handler = root.profileHandler();
        if (!handler || typeof handler.setMode !== "function")
            return false;
        const out = String(handler.setMode(clean) ?? "");
        root.syncStatusFromHost();
        if (out === clean) {
            root.activeMode = clean;
            root.statusIsError = false;
            root.statusMessage = "";
            return true;
        }
        return false;
    }

    // Build minimal valid profile JSON with `extends` and only overridden mode/tokens/slots.
    function buildProfileDocument(name: string, baseName: string, mode: string, tokensObj: var, slotsObj: var): var {
        const baseProf = root.findProfile(baseName);
        const baseMode = String(baseProf?.mode || "dark");
        const baseTokens = baseProf?.tokens ?? ({});
        const baseSlots = baseProf?.slots ?? ({});

        const doc = {
            name: name,
            extends: baseName
        };

        if (mode !== baseMode)
            doc.mode = mode;

        const diffTokens = ({});
        const tKeys = Object.keys(tokensObj || ({}));
        for (let i = 0; i < tKeys.length; i++) {
            const k = tKeys[i];
            const v = tokensObj[k];
            if (typeof v === "string") {
                const norm = v.trim().toLowerCase();
                const baseNorm = String(baseTokens[k] ?? "").trim().toLowerCase();
                if (norm !== "" && norm !== baseNorm)
                    diffTokens[k] = norm;
            } else if (v !== undefined && v !== baseTokens[k]) {
                diffTokens[k] = v;
            }
        }
        if (Object.keys(diffTokens).length > 0)
            doc.tokens = diffTokens;

        const diffSlots = ({});
        const sKeys = Object.keys(slotsObj || ({})).sort();
        for (let i = 0; i < sKeys.length; i++) {
            const slot = sKeys[i];
            const impl = String(slotsObj[slot] ?? "").trim();
            if (impl !== "" && impl !== String(baseSlots[slot] ?? ""))
                diffSlots[slot] = { impl: impl };
        }
        if (Object.keys(diffSlots).length > 0)
            doc.slots = diffSlots;

        return doc;
    }

    function saveCustomStyle(name: string, baseName: string, mode: string, tokensObj: var, slotsObj: var, applyAfter: bool): void {
        const cleanName = String(name ?? "").trim();
        const cleanBase = String(baseName ?? "").trim();
        const cleanMode = String(mode ?? "dark").trim();

        if (root.isReservedName(cleanName)) {
            root.statusIsError = true;
            root.statusMessage = '"none" is reserved for plain Caelestia; choose another name';
            return;
        }
        if (root.isShippedName(cleanName)) {
            root.statusIsError = true;
            root.statusMessage = `"${cleanName}" is a built-in style name; choose another`;
            return;
        }

        const handler = root.profileHandler();
        if (!handler || typeof handler.saveUserProfile !== "function") {
            root.statusIsError = true;
            root.statusMessage = "Profile manager does not support saving user styles";
            return;
        }

        const doc = root.buildProfileDocument(cleanName, cleanBase, cleanMode, tokensObj, slotsObj);
        const jsonText = `${JSON.stringify(doc, null, 2)}\n`;
        let res = ({});
        try {
            res = JSON.parse(String(handler.saveUserProfile(cleanName, jsonText) || "{}"));
        } catch (e) {
            res = { ok: false, error: String(e) };
        }

        if (!res.ok || (res.error && String(res.error) !== "")) {
            root.statusIsError = true;
            root.statusMessage = String(res.error || "Failed to save style");
            root.refresh();
            return;
        }

        let applied = false;
        if (applyAfter)
            applied = root.switchTo(cleanName);
        if (!applyAfter || applied) {
            root.statusIsError = false;
            root.statusMessage = applied
                ? `Saved and applied "${cleanName}"`
                : `Saved "${cleanName}"`;
        }
        root.refresh();
        root.saved(cleanName, applied);
    }

    function formatSlotName(slot: string): string {
        const names = ({
            bar: "Taskbar / bar",
            launcher: "Launcher / start menu",
            lock: "Lock screen",
            power: "Power menu",
            notifications: "Notifications",
            quickSettings: "Quick settings",
            osd: "Volume & brightness OSD",
            wallpaper: "Wallpaper",
            altTab: "Window switcher (Alt+Tab)",
            taskView: "Task view",
            widgets: "Widgets",
            screenshot: "Screenshot tool",
            polkit: "Permission prompt",
            snap: "Window snap preview"
        });
        if (names[slot])
            return names[slot];
        const spaced = String(slot).replace(/([a-z])([A-Z])/g, "$1 $2").replace(/[_-]+/g, " ");
        return spaced.length > 0 ? spaced.charAt(0).toUpperCase() + spaced.slice(1) : slot;
    }

    Component.onCompleted: refresh()
}
