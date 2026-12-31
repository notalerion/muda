pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.modules.launcher.services
import qs.services
import qs.utils

Scope {
    id: root

    property bool active: false
    property var sessionHost: null
    property var tr: text => text
    readonly property var firstBarRoles: ["web-browser", "files", "store"]
    property var pinnedBar: root.active ? root.firstBarRoles.map(root.installedForRole).filter(id => id !== "") : []
    property int identityRevision: 0
    property var identityRoles: ({})
    property var identityByDesktopId: ({})
    property var identityByWmClass: ({})
    property var identityByRole: ({})

    signal pinsChanged

    Component {
        id: identityFileComp

        FileView {
            preload: false
            blockLoading: true
            blockAllReads: true
            printErrors: false
        }
    }

    readonly property AppIcons icons: Icons.apps
    property string mode: "dark"
    onModeChanged: icons.mode = mode

    Connections {
        target: root.icons

        function onIndexChanged(): void {
            root.identityRevision += 1;
        }
        function onReadyChanged(): void {
            root.identityRevision += 1;
        }
    }

    Connections {
        target: Programs

        function onRevisionChanged(): void {
            root.identityRevision += 1;
        }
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
        return Quickshell.shellPath("../modules");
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

    property var lastIdentity: ["", "", ""]

    // The user picked another program for a job
    function reloadChoice() {
        loadIdentityMap(...lastIdentity);
    }

    function putChosenFirst(merged, choice) {
        if (choice?.format !== 1 || !choice.roles)
            return;
        for (const role of Object.keys(choice.roles)) {
            const id = String(choice.roles[role]?.app ?? "");
            if (id !== "" && merged[role])
                merged[role].desktopIds = [id, ...merged[role].desktopIds.filter(d => normalizeKey(d) !== normalizeKey(id))];
        }
    }

    function loadIdentityMap(styleName, fallbackStyle, profilesRoot) {
        lastIdentity = [styleName, fallbackStyle, profilesRoot];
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
                putChosenFirst(merged, readJsonSync(`${userModules}/apps/choice.json`));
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
        for (let i = 0; i < spec.desktopIds.length; i++) {
            const did = String(spec.desktopIds[i] ?? "").trim();
            if (!did)
                continue;
            const normDid = normalizeKey(did);
            if (roleKey === "settings" && normDid === "muda-settings")
                return normDid;
            if (DesktopEntries.byId(did) || DesktopEntries.byId(normDid))
                return normDid;
        }
        return normalizeKey(spec.desktopIds[0]);
    }

    function installedForRole(role) {
        const known = DesktopEntries.applications.values.length + identityRevision;
        const spec = known > 0 ? identityRoles[role] : null;
        return spec ? String(DesktopEntries.byId(primaryDesktopId(role, spec))?.id ?? "") : "";
    }

    function isPrimaryMatch(roleKey, spec, norm, entryNorm) {
        const winner = primaryDesktopId(roleKey, spec);
        if (!winner)
            return true;
        if (norm === normalizeKey(roleKey))
            return true;
        // Our own programs have the name of their role, also when another program is the first choice for it
        if (norm.startsWith("muda-"))
            return true;
        const winStem = shortStem(winner);
        if (norm === winner || entryNorm === winner || norm === winStem || entryNorm === winStem)
            return true;
        // Reject secondary desktopIds in the same role (e.g. Kate when KWrite is installed)
        const dids = spec.desktopIds || [];
        for (let i = 0; i < dids.length; i++) {
            const d = normalizeKey(dids[i]);
            if (!d || d === winner)
                continue;
            if (norm === d || entryNorm === d || norm === shortStem(d))
                return false;
        }
        return true;
    }

    function identity(appId) {
        const _rev = identityRevision;
        const raw = String(appId ?? "").trim();
        const box = root._cache;
        if (box.identRev !== _rev) {
            box.identRev = _rev;
            box.identById = ({});
            box.identCount = 0;
        } else if (box.identById[raw] !== undefined) {
            return box.identById[raw];
        }
        const entry = raw && normalizeKey(raw) !== "muda" /* else its phone window is found */ ? (DesktopEntries.byId(raw) ?? DesktopEntries.heuristicLookup(raw) ?? DesktopEntries.byId(icons.idOf(raw))) : null;
        const own = !entry && normalizeKey(raw) === "muda-settings" ? ownSettings : null;
        const origName = String(entry?.name ?? own?.name ?? raw);
        const origIcon = String(entry?.icon ?? own?.icon ?? "");

        const norm = normalizeKey(raw);
        const entryNorm = entry?.id ? normalizeKey(entry.id) : "";
        const roleKey = (norm && identityByDesktopId[norm])
            || (entryNorm && identityByDesktopId[entryNorm])
            || (norm && identityByWmClass[norm])
            || (norm && identityByRole[norm])
            || "";

        let result = null;
        if (roleKey && identityRoles[roleKey]) {
            const spec = identityRoles[roleKey];
            if (!spec.preserveOriginal && isPrimaryMatch(roleKey, spec, norm, entryNorm)) {
                const hasNameOverride = Boolean(spec.name && spec.name.trim() !== "");
                const hasIconOverride = Boolean(spec.icon && spec.icon.trim() !== "");
                const nextName = hasNameOverride ? spec.name : origName;
                const nextIcon = hasIconOverride ? spec.icon : origIcon;
                const overridden = hasNameOverride || hasIconOverride;
                result = {
                    role: roleKey,
                    name: nextName,
                    origName: origName,
                    icon: nextIcon,
                    iconPath: icons.classIcon(raw) || resolveIconPath(nextIcon),
                    overridden: overridden
                };
            }
        }

        if (!result) {
            result = {
                role: "",
                name: origName,
                origName: origName,
                icon: origIcon,
                iconPath: icons.classIcon(raw) || resolveIconPath(origIcon),
                overridden: false
            };
        }
        if (box.identCount >= 512) {
            box.identById = ({});
            box.identCount = 0;
        }
        box.identById[raw] = result;
        box.identCount += 1;
        return result;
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

    readonly property var _cache: ({
        rev: -1,
        identRev: -1,
        identById: ({}),
        identCount: 0,
        byId: ({}),
        byIdPersistent: ({}),
        meta: ({}),
        searchRef: null,
        searchMap: ({}),
        searchCount: 0
    })

    function formatEntry(e) {
        const box = root._cache;
        if (box.rev !== root.identityRevision) {
            box.rev = root.identityRevision;
            box.byId = ({});
        }
        const id = String(e.id ?? "");
        const rawName = String(e.name ?? "");
        const freq = Number(e.frequency ?? 0);
        if (id !== "") {
            const hit = box.byId[id];
            if (hit && hit.rawName === rawName && hit.frequency === freq)
                return hit;
        }

        const ident = identity(id);
        const prev = id !== "" ? box.byIdPersistent[id] : undefined;
        if (prev
            && prev.rawName === rawName
            && prev.frequency === freq
            && prev.name === ident.name
            && prev.icon === ident.icon
            && prev.iconPath === ident.iconPath
            && prev.role === ident.role
            && prev.overridden === ident.overridden) {
            box.byId[id] = prev;
            return prev;
        }

        const rawCats = String(e.categories ?? "");
        const metaKey = `${id}\0${rawCats}`;
        let meta = box.meta[metaKey];
        if (!meta) {
            const norm = normalizeKey(id);
            const dot = norm.lastIndexOf(".");
            meta = {
                categories: rawCats.split(/[ ,;]+/).filter(c => c !== ""),
                stemLower: dot >= 0 ? norm.slice(dot + 1) : norm,
                normId: norm
            };
            box.meta[metaKey] = meta;
        }

        const formatted = {
            id: id,
            name: ident.name,
            rawName: rawName,
            comment: String(e.comment ?? ""),
            icon: ident.icon,
            iconPath: ident.iconPath,
            role: ident.role,
            overridden: ident.overridden,
            genericName: String(e.genericName ?? ""),
            // One text with spaces from AppDb, a list from a .desktop entry
            categories: meta.categories,
            frequency: freq,
            _nameLower: String(ident.name ?? "").toLowerCase(),
            _roleLower: String(ident.role ?? "").toLowerCase(),
            _stemLower: meta.stemLower,
            _normId: meta.normId
        };
        if (id !== "") {
            box.byId[id] = formatted;
            box.byIdPersistent[id] = formatted;
        }
        return formatted;
    }

    // Our settings window is part of the shell: listed and found also without a .desktop file
    readonly property var ownSettings: ({
        id: "muda-settings",
        name: qsTr("Settings"),
        genericName: "Ajustes Configuración Definições Configurações Control panel",
        comment: "",
        icon: "preferences-system",
        categories: ["Settings"]
    })

    readonly property var entries: {
        const _rev = identityRevision;
        if (!root.active)
            return [];
        const src = Apps.list;
        const all = new Array(src.length);
        let hasOwn = false;
        for (let i = 0; i < src.length; i++) {
            const item = formatEntry(src[i]);
            all[i] = item;
            if (item._normId === "muda-settings")
                hasOwn = true;
        }
        if (!hasOwn)
            all.push(formatEntry(ownSettings));
        return all;
    }

    readonly property var favourites: root.active ? GlobalConfig.launcher.favouriteApps : []

    function search(query) {
        const _rev = identityRevision;
        const allEntries = entries;
        const q = String(query ?? "").trim();
        if (q === "")
            return allEntries;
        const ql = q.toLowerCase();
        const box = root._cache;
        if (box.searchRef !== allEntries) {
            box.searchRef = allEntries;
            box.searchMap = ({});
            box.searchCount = 0;
        } else if (box.searchMap[ql] !== undefined) {
            return box.searchMap[ql];
        }

        const seen = ({});
        const out = [];
        let own = null;
        for (let i = 0; i < allEntries.length; i++) {
            const item = allEntries[i];
            if (item._normId === "muda-settings")
                own = item;
            if (item.overridden && (item._nameLower.includes(ql) || item._roleLower.includes(ql) || item._stemLower.includes(ql))) {
                seen[item.id] = true;
                out.push(item);
            }
        }
        if (own && !seen[own.id] && ql.length > 1 && `${own._nameLower} ${ownSettings.genericName.toLowerCase()}`.split(" ").some(w => w.startsWith(ql))) {
            seen[own.id] = true;
            out.unshift(own);
        }
        const rawMatches = Apps.search(q);
        for (let i = 0; i < rawMatches.length; i++) {
            const rawItem = rawMatches[i];
            const id = String(rawItem.id ?? "");
            if (!seen[id]) {
                seen[id] = true;
                out.push(box.byId[id] ?? formatEntry(rawItem));
            }
        }
        if (box.searchCount >= 64) {
            box.searchMap = ({});
            box.searchCount = 0;
        }
        box.searchMap[ql] = out;
        box.searchCount += 1;
        return out;
    }

    // The file manager opens through modules/files/open, with the look of the style
    function isFiles(entry) {
        return Boolean(root.sessionHost) && ["org.kde.dolphin", "muda-files"].includes(String(entry?.id ?? ""));
    }

    function launch(appId) {
        const id = String(appId ?? "");
        if (normalizeKey(id) === "muda-settings" && root.sessionHost) {
            root.sessionHost.openSettings("");
            return;
        }
        const entry = DesktopEntries.byId(id) ?? DesktopEntries.heuristicLookup(id);
        if (root.isFiles(entry))
            root.sessionHost.execApp("explorer");
        else if (entry)
            Apps.launch(entry);
    }

    function toggleFavourite(appId) {
        const id = String(appId ?? "");
        if (!id)
            return;
        const cur = [...GlobalConfig.launcher.favouriteApps];
        const idx = cur.indexOf(id);
        if (idx >= 0)
            cur.splice(idx, 1);
        else
            cur.push(id);
        GlobalConfig.launcher.favouriteApps = cur;
    }

    function toggleBarPin(appId) {
        const id = String(appId ?? "");
        if (!id)
            return;
        const cur = [...pinnedBar];
        const idx = cur.indexOf(id);
        if (idx >= 0)
            cur.splice(idx, 1);
        else
            cur.push(id);
        pinnedBar = cur;
        root.pinsChanged();
    }

    function setBarPins(ids) {
        pinnedBar = ids.map(String);
        root.pinsChanged();
    }

    function entryOf(appId) {
        const id = String(appId ?? "");
        return id === "" ? null : DesktopEntries.byId(id) ?? DesktopEntries.heuristicLookup(id) ?? DesktopEntries.byId(icons.idOf(id));
    }

    // The application a window belongs to, "" when unknown
    function desktopId(windowClass) {
        return String(entryOf(windowClass)?.id ?? "");
    }

    // What the program itself offers in its menu: { name, icon, run }
    function actions(appId) {
        return [...(entryOf(appId)?.actions ?? [])].map(a => ({
            name: String(a.name ?? ""),
            icon: String(a.icon ?? ""),
            run: () => {
                if (!Limits.allowed(String(entryOf(appId)?.id ?? "")))
                    return;
                if (root.isFiles(entryOf(appId)) && a.id === "new-window")
                    root.sessionHost.execApp("explorer");
                else
                    a.execute();
            }
        }));
    }

    function isOwn(entry) {
        return !entry || normalizeKey(entry.id).startsWith("muda") || root.isFiles(entry);
    }

    function uninstall(appId) {
        const entry = entryOf(appId);
        if (!root.isOwn(entry))
            Quickshell.execDetached([`${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/store/open`, `remove:${entry.id}`]);
    }

    // The menu of a program: { id: open | action | favourite | bar | properties | uninstall, text, icon, on, leaves, run }
    // places: which of "favourite" and "bar" the caller has. leaves: the launcher closes with it
    function menu(appId, places) {
        const entry = entryOf(appId);
        const id = String(appId ?? "");
        const favourite = favourites.includes(id);
        const inBar = pinnedBar.includes(id);
        return [
            { id: "open", text: root.tr("Open"), leaves: true, run: () => root.launch(id) },
            ...actions(id).map(a => ({ id: "action", text: a.name, icon: a.icon, leaves: true, run: a.run })),
            { id: "favourite", text: favourite ? root.tr("Unpin") : root.tr("Pin to the top"), on: favourite, run: () => root.toggleFavourite(id) },
            { id: "bar", text: inBar ? root.tr("Unpin from taskbar") : root.tr("Pin to taskbar"), on: inBar, run: () => root.toggleBarPin(id) },
            { id: "properties", text: root.tr("Properties"), leaves: true, run: () => root.showProperties(id) },
            { id: "uninstall", text: root.tr("Uninstall"), leaves: true, run: () => root.uninstall(id) }
        ].filter(e => {
            if (["favourite", "bar"].includes(e.id))
                return places.includes(e.id);
            return e.id === "properties" ? entry !== null : e.id !== "uninstall" || !root.isOwn(entry);
        });
    }

    // One file in this program. No shell: the path is one argument
    function openWith(appId, path) {
        const entry = entryOf(appId);
        const file = String(path ?? "");
        if (entry && Limits.allowed(entry.id) && !entry.runInTerminal && file.startsWith("/"))
            AppRun.start([...entry.command, file], "");
    }

    // The Properties window of modules/twins
    function showProperties(appId) {
        const entry = entryOf(appId);
        const modules = String(Quickshell.env("MUDA_MODULES_ROOT") || "") || Quickshell.shellPath("../modules");
        if (entry)
            AppRun.start([`${modules}/twins/open`, "properties", `app:${entry.id}.desktop`], "");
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
