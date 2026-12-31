import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property var sessionHost: null
    property var entries: [
        { id: "terminal", name: "Terminal" },
        { id: "files", name: "Files" },
        { id: "browser", name: "Browser" },
        { id: "mail", name: "Mail" },
        { id: "notes", name: "Notes" },
        { id: "settings", name: "Settings" }
    ]
    property var favourites: ["terminal", "files", "browser", "settings"]
    property var pinnedBar: ["files", "browser", "terminal"]
    property int identityRevision: 0
    property var identityRoles: ({})
    property var identityByDesktopId: ({})
    property var identityByWmClass: ({})
    property var identityByRole: ({})

    Component {
        id: identityFileComp

        FileView {
            preload: false
            blockLoading: true
            blockAllReads: true
            printErrors: false
        }
    }

    AppIcons {
        id: icons
        onIndexChanged: root.identityRevision += 1
    }

    function normalizeKey(id) {
        return String(id ?? "").trim().toLowerCase().replace(/\.desktop$/, "");
    }

    function resolveIconPath(iconName) {
        return icons.icon(String(iconName ?? ""));
    }

    function readJsonSync(filePath) {
        const fv = identityFileComp.createObject(root);
        if (!fv)
            return null;
        let failed = false;
        fv.loadFailed.connect(() => { failed = true; });
        fv.path = filePath;
        fv.reload();
        const raw = failed ? "" : fv.text();
        fv.destroy();
        if (failed || !raw)
            return null;
        try {
            return JSON.parse(raw);
        } catch (e) {
            return null;
        }
    }

    function resolveShippedModulesRoot(profilesRoot) {
        const envDir = String(Quickshell.env("MUDA_MODULES_ROOT") || "").trim();
        if (envDir !== "")
            return envDir.replace(/\/+$/, "");
        const pRoot = String(profilesRoot || "").replace(/\/+$/, "");
        if (pRoot.endsWith("/prototype/profiles"))
            return pRoot.slice(0, -"/prototype/profiles".length) + "/modules";
        if (pRoot.endsWith("/shell/profiles"))
            return pRoot.slice(0, -"/shell/profiles".length) + "/modules";
        const pwd = String(Quickshell.env("PWD") || "").trim().replace(/\/+$/, "");
        if (pwd !== "" && readJsonSync(`${pwd}/modules/apps/styles/windows.json`) !== null)
            return `${pwd}/modules`;
        return Quickshell.shellPath("../../modules");
    }

    function resolveUserModulesRoot() {
        const userDir = String(Quickshell.env("MUDA_USER_DIR") || "").trim();
        if (userDir !== "")
            return `${userDir.replace(/\/+$/, "")}/modules`;
        const xdg = String(Quickshell.env("XDG_CONFIG_HOME") || "").trim();
        if (xdg !== "")
            return `${xdg.replace(/\/+$/, "")}/muda/modules`;
        const home = String(Quickshell.env("HOME") || "").trim();
        return home !== "" ? `${home.replace(/\/+$/, "")}/.config/muda/modules` : "";
    }

    function mergeOverlay(merged, data) {
        if (!data || data.format !== 1 || !data.roles || typeof data.roles !== "object")
            return;
        const roleKeys = Object.keys(data.roles);
        for (let i = 0; i < roleKeys.length; i++) {
            const roleKey = roleKeys[i];
            const src = data.roles[roleKey];
            if (!src || typeof src !== "object")
                continue;
            const cur = merged[roleKey] || { name: "", icon: "", desktopIds: [], wmClasses: [], preserveOriginal: false };
            if (typeof src.name === "string")
                cur.name = src.name;
            if (typeof src.icon === "string")
                cur.icon = src.icon;
            if (Array.isArray(src.desktopIds))
                cur.desktopIds = src.desktopIds.map(String);
            if (Array.isArray(src.wmClasses))
                cur.wmClasses = src.wmClasses.map(String);
            if (typeof src.preserveOriginal === "boolean")
                cur.preserveOriginal = src.preserveOriginal;
            merged[roleKey] = cur;
        }
    }

    function loadIdentityMap(styleName, fallbackStyle, profilesRoot) {
        const cleanStyle = String(styleName ?? "").trim();
        const cleanFallback = String(fallbackStyle ?? "").trim();
        const isSafe = s => /^[a-zA-Z0-9_-]+$/.test(s);
        const styles = [];
        if (cleanFallback !== "" && isSafe(cleanFallback))
            styles.push(cleanFallback);
        if (cleanStyle !== "" && isSafe(cleanStyle) && !styles.includes(cleanStyle))
            styles.push(cleanStyle);

        const merged = ({});
        if (styles.length > 0) {
            const shippedModules = resolveShippedModulesRoot(profilesRoot);
            const userModules = resolveUserModulesRoot();
            for (let i = 0; i < styles.length; i++)
                mergeOverlay(merged, readJsonSync(`${shippedModules}/apps/styles/${styles[i]}.json`));
            if (Object.keys(merged).length === 0)
                console.warn(`[apps] nothing for ${styles.join(", ")} in ${shippedModules}/apps/styles: programs keep their own names and icons`);
            if (userModules !== "") {
                for (let i = 0; i < styles.length; i++)
                    mergeOverlay(merged, readJsonSync(`${userModules}/apps/styles/${styles[i]}.json`));
            }
        }

        const byDesktopId = ({});
        const byWmClass = ({});
        const byRole = ({});
        const roleKeys = Object.keys(merged);
        for (let i = 0; i < roleKeys.length; i++) {
            const rk = roleKeys[i];
            const spec = merged[rk];
            byRole[normalizeKey(rk)] = rk;
            for (let j = 0; j < spec.desktopIds.length; j++) {
                const k = normalizeKey(spec.desktopIds[j]);
                if (k)
                    byDesktopId[k] = rk;
            }
            for (let j = 0; j < spec.wmClasses.length; j++) {
                const k = normalizeKey(spec.wmClasses[j]);
                if (k)
                    byWmClass[k] = rk;
            }
        }

        identityRoles = merged;
        identityByDesktopId = byDesktopId;
        identityByWmClass = byWmClass;
        identityByRole = byRole;
        identityRevision += 1;
        icons.use(styles[styles.length - 1] ?? "", merged);
    }

    function shortStem(id) {
        const n = normalizeKey(id);
        const dot = n.lastIndexOf(".");
        return dot >= 0 ? n.slice(dot + 1) : n;
    }

    function primaryDesktopId(roleKey, spec) {
        if (!spec || !Array.isArray(spec.desktopIds) || spec.desktopIds.length === 0)
            return "";
        const entryIds = ({});
        for (let i = 0; i < entries.length; i++) {
            if (entries[i] && entries[i].id)
                entryIds[normalizeKey(entries[i].id)] = true;
        }
        // Prefer the first desktopId present in active entries or DesktopEntries
        for (let i = 0; i < spec.desktopIds.length; i++) {
            const did = String(spec.desktopIds[i] ?? "").trim();
            const normDid = normalizeKey(did);
            if (!normDid)
                continue;
            if (entryIds[normDid])
                return normDid;
        }
        for (let i = 0; i < spec.desktopIds.length; i++) {
            const did = String(spec.desktopIds[i] ?? "").trim();
            const normDid = normalizeKey(did);
            if (!normDid)
                continue;
            if (roleKey === "settings" && normDid === "muda-settings")
                return normDid;
            if (DesktopEntries.byId(did) || DesktopEntries.byId(normDid))
                return normDid;
        }
        return normalizeKey(spec.desktopIds[0]);
    }

    function isPrimaryMatch(roleKey, spec, norm) {
        const winner = primaryDesktopId(roleKey, spec);
        if (!winner)
            return true;
        if (norm === normalizeKey(roleKey))
            return true;
        if (norm === winner || norm === shortStem(winner))
            return true;
        // Our own programs have the name of their role, also when another program is the first choice for it
        if (norm.startsWith("muda-"))
            return true;
        // Reject secondary desktopIds in the same role (e.g. Kate when KWrite is installed)
        const dids = spec.desktopIds || [];
        for (let i = 0; i < dids.length; i++) {
            const d = normalizeKey(dids[i]);
            if (!d || d === winner)
                continue;
            if (norm === d || norm === shortStem(d))
                return false;
        }
        return true;
    }

    function identity(appId) {
        const _rev = identityRevision;
        const raw = String(appId ?? "").trim();
        const norm = normalizeKey(raw);
        const match = entries.find(e => normalizeKey(e.id) === norm);
        const origName = String(match?.name ?? raw);
        const origIcon = String(match?.icon ?? "");

        const roleKey = (norm && identityByDesktopId[norm])
            || (norm && identityByWmClass[norm])
            || (norm && identityByRole[norm])
            || "";

        if (roleKey && identityRoles[roleKey]) {
            const spec = identityRoles[roleKey];
            if (!spec.preserveOriginal && isPrimaryMatch(roleKey, spec, norm)) {
                const hasNameOverride = Boolean(spec.name && spec.name.trim() !== "");
                const hasIconOverride = Boolean(spec.icon && spec.icon.trim() !== "");
                const nextName = hasNameOverride ? spec.name : origName;
                const nextIcon = hasIconOverride ? spec.icon : origIcon;
                const overridden = hasNameOverride || hasIconOverride;
                return {
                    role: roleKey,
                    name: nextName,
                    origName: origName,
                    icon: nextIcon,
                    iconPath: icons.classIcon(raw) || resolveIconPath(nextIcon),
                    overridden: overridden
                };
            }
        }

        return {
            role: "",
            name: origName,
            origName: origName,
            icon: origIcon,
            iconPath: icons.classIcon(raw) || resolveIconPath(origIcon),
            overridden: false
        };
    }

    function formatTitle(appId, rawTitle) {
        const title = String(rawTitle ?? "").trim();
        const ident = identity(appId);
        if (title === "")
            return ident.name;
        const spec = ident.role ? identityRoles[ident.role] : null;
        if (!ident.overridden || !ident.name || !(spec && spec.name && spec.name.trim() !== ""))
            return title;

        const candidates = [];
        const addCand = s => {
            const t = String(s ?? "").trim();
            if (t.length >= 3 && !candidates.includes(t))
                candidates.push(t);
        };
        addCand(ident.origName);
        addCand(shortStem(appId));
        if (spec && Array.isArray(spec.wmClasses)) {
            for (let i = 0; i < spec.wmClasses.length; i++) {
                const wc = String(spec.wmClasses[i] ?? "").trim();
                const shortWc = wc.includes(".") ? wc.split(".").pop() : wc;
                addCand(shortWc);
            }
        }
        if (spec && Array.isArray(spec.desktopIds)) {
            for (let i = 0; i < spec.desktopIds.length; i++)
                addCand(shortStem(spec.desktopIds[i]));
        }

        const lowerTitle = title.toLowerCase();
        const seps = [" — ", " – ", " - "];
        for (let i = 0; i < candidates.length; i++) {
            const lc = candidates[i].toLowerCase();
            if (lowerTitle === lc)
                return ident.name;
            for (let j = 0; j < seps.length; j++) {
                const suffix = seps[j] + lc;
                if (lowerTitle.endsWith(suffix))
                    return title.slice(0, title.length - lc.length) + ident.name;
            }
        }
        return title;
    }

    function search(query) {
        const _rev = identityRevision;
        const q = String(query ?? "").trim().toLowerCase();
        if (q === "")
            return entries;
        return entries.filter(e => {
            const ident = identity(e.id);
            return String(e.name ?? "").toLowerCase().includes(q)
                || ident.name.toLowerCase().includes(q)
                || ident.role.toLowerCase().includes(q)
                || normalizeKey(e.id).split(".").pop().includes(q);
        });
    }

    function launch(appId) {
        if (normalizeKey(appId) === "muda-settings" && root.sessionHost) {
            root.sessionHost.openSettings("");
            return;
        }
        console.info(`[services.apps] launch stub: ${appId}`);
    }

    function toggleFavourite(appId) {
        favourites = favourites.includes(appId) ? favourites.filter(id => id !== appId) : [...favourites, appId];
    }
    function toggleBarPin(appId) {
        const id = String(appId ?? "");
        setBarPins(pinnedBar.includes(id) ? pinnedBar.filter(p => p !== id) : [...pinnedBar, id]);
    }

    function setBarPins(ids) {
        pinnedBar = ids.map(String);
    }

    function desktopId(windowClass) {
        return DesktopEntries.byId(String(windowClass ?? ""))?.id ?? "";
    }

    // What the program itself offers in its menu: { name, icon, run }
    function actions(appId) {
        return [...(DesktopEntries.byId(String(appId ?? ""))?.actions ?? [])].map(a => ({
            name: String(a.name ?? ""),
            icon: String(a.icon ?? ""),
            run: () => console.info(`[services.apps] action stub: ${a.name}`)
        }));
    }

    function openWith(appId, path) {
        console.info(`[services.apps] openWith stub: ${appId}`);
    }

    function menu(appId, places) {
        return [
            { id: "open", text: "Open", leaves: true, run: () => root.launch(appId) },
            ...actions(appId).map(a => ({ id: "action", text: a.name, icon: a.icon, leaves: true, run: a.run })),
            { id: "favourite", text: "Pin to the top", on: favourites.includes(appId), run: () => root.toggleFavourite(appId) },
            { id: "bar", text: "Pin to taskbar", on: pinnedBar.includes(appId), run: () => root.toggleBarPin(appId) },
            { id: "uninstall", text: "Uninstall", leaves: true, run: () => console.info(`[services.apps] uninstall stub: ${appId}`) }
        ].filter(e => !["favourite", "bar"].includes(e.id) || places.includes(e.id));
    }

    function showProperties(appId) {
        console.info(`[services.apps] showProperties stub: ${appId}`);
    }

    readonly property string genericIcon: icons.generic

    // The first name that has a picture, else the neutral one
    function iconForAny(names) {
        for (const name of names) {
            const hit = String(name ?? "") === "" ? "" : iconFor(name);
            if (hit !== "" && hit !== icons.generic)
                return hit;
        }
        return icons.generic;
    }

    function iconForTray(item) {
        return icons.tray(String(item?.icon ?? ""), String(item?.id ?? ""), String(item?.title ?? "")) || icons.generic;
    }

    // A plain icon name, such as a tray or status icon. "" when no theme has it
    function iconNamed(name) {
        return icons.icon(String(name ?? ""));
    }

    // An app id, window class, program or icon name. Always an address: at worst a neutral picture
    function iconFor(appId) {
        const raw = String(appId ?? "").trim();
        if (/^(\/|file:|image:|qrc:|qs:|data:)/.test(raw))
            return icons.icon(raw);
        return identity(raw).iconPath || icons.app(raw) || icons.generic;
    }
}
