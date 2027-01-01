pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.modules.launcher.services
import qs.pieces
import qs.services
import qs.utils
import Caelestia.I18n

Scope {
    id: root

    property bool active: false
    property var sessionHost: null
    property var closedHost: null
    property var keysHost: null
    readonly property var firstBarRoles: ["web-browser", "files", "store"]
    readonly property var firstPins: root.active ? root.firstBarRoles.map(root.installedForRole).filter(id => id !== "") : []
    required property Kept pins
    readonly property var pinnedBar: root.pins.values.pinnedBar.map(String)

    // "Open the last closed window" (services.closedWindows) is found like a program too, while there is one
    readonly property string closedId: "muda-reopen-closed"
    readonly property var closedEntry: {
        const last = root.closedHost?.last ?? null;
        return last === null ? null : {
            id: root.closedId,
            name: Tr.tr("Open the last closed window"),
            comment: root.closedHost.about,
            genericName: "",
            icon: "",
            iconPath: root.identity(last.class).iconPath,
            role: "closed",
            overridden: true,
            categories: [],
            frequency: 0
        };
    }

    function closedFor(typed: string): var {
        const words = "reopen undo close mistake reabrir abrir ventana cerrada janela fechada";
        return root.closedEntry === null || typed.length < 4 ? [] : Find.findBeginning([root.closedEntry], typed, e => `${e.name} ${words}`);
    }

    function isGone(id: string): bool {
        return normalizeKey(id) !== "muda-settings" && !DesktopEntries.byId(id);
    }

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
        return Json.read(raw, null, filePath);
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

    function rolesBy(roles, namesOf) {
        const found = ({});
        for (const role of Object.keys(roles)) {
            for (const key of namesOf(role, roles[role]).map(normalizeKey).filter(Boolean))
                found[key] = role;
        }
        return found;
    }

    property var lastIdentity: ["", ""]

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

    function loadIdentityMap(styleName, fallbackStyle) {
        lastIdentity = [styleName, fallbackStyle];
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
            const userModules = `${Paths.own}/modules`;
            for (let i = 0; i < styles.length; i++)
                mergeOverlay(merged, readJsonSync(`${Paths.modules}/apps/styles/${styles[i]}.json`));
            if (Object.keys(merged).length === 0)
                console.warn(`[apps] nothing for ${styles.join(", ")} in ${Paths.modules}/apps/styles: programs keep their own names and icons`);
            for (let i = 0; i < styles.length; i++)
                mergeOverlay(merged, readJsonSync(`${userModules}/apps/styles/${styles[i]}.json`));
            putChosenFirst(merged, readJsonSync(`${userModules}/apps/choice.json`));
        }

        identityRoles = merged;
        identityByDesktopId = rolesBy(merged, (role, spec) => spec.desktopIds);
        identityByWmClass = rolesBy(merged, (role, spec) => spec.wmClasses);
        identityByRole = rolesBy(merged, role => [role]);
        identityRevision += 1;
        icons.use(styles[0] ?? "", merged);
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
        if (raw === root.closedId)
            return { role: "closed", name: root.closedEntry?.name ?? "", origName: "", icon: "", iconPath: root.closedEntry?.iconPath ?? root.icons.generic, overridden: true };
        const box = root._cache;
        if (box.identRev !== _rev) {
            box.identRev = _rev;
            box.identById = ({});
            box.identCount = 0;
        } else if (box.identById[raw] !== undefined) {
            return box.identById[raw];
        }
        const entry = raw && normalizeKey(raw) !== "muda" /* else its phone window is found */ ? (DesktopEntries.byId(raw) ?? DesktopEntries.heuristicLookup(raw) ?? DesktopEntries.byId(icons.idOf(raw))) : null;
        const own = entry ? null : root.ownWindows[normalizeKey(raw)] ?? null;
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

        const candidates = [ident.origName, shortStem(appId), ...spec.wmClasses.map(c => c.trim().split(".").pop()), ...spec.desktopIds.map(shortStem)]
            .map(name => name.trim()).filter(name => name.length >= 3);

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

    // Without a style nothing writes menu entries for them (modules/apps/apply.py)
    readonly property var ownWindows: ({
        "muda-settings": root.ownSettings,
        "muda-notepad": { name: Tr.tr("Notepad"), icon: "accessories-text-editor" },
        "muda-calculator": { name: Tr.tr("Calculator"), icon: "accessories-calculator" },
        "muda-task-manager": { name: Tr.tr("Task Manager"), icon: "utilities-system-monitor" },
        "muda-services": { name: Tr.tr("Services"), icon: "preferences-system-services" },
        "muda-store": { name: Tr.tr("Store"), icon: "system-software-install" },
        "muda-disk-management": { name: Tr.tr("Disk Management"), icon: "drive-harddisk" },
        "muda-system": { name: Tr.tr("System Properties"), icon: "computer" },
        "muda-properties": { name: Tr.tr("Properties"), icon: "document-properties" },
        "muda-photos": { name: Tr.tr("Bring photos over"), icon: "camera-photo" },
        "muda-filetools": { name: Tr.tr("File tools"), icon: "system-file-manager" },
        "muda-format": { name: Tr.tr("Format"), icon: "drive-removable-media" }
    })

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

    // Installed in the last week and not opened yet, the newest first
    readonly property var newest: {
        const came = NewPrograms.fresh;
        return root.entries.filter(e => came[e.id] !== undefined).sort((a, b) => came[b.id] - came[a.id]);
    }

    function isNew(id: string): bool {
        return NewPrograms.has(id);
    }

    readonly property var pinned: [...GlobalConfig.launcher.favouriteApps]
    readonly property var favourites: root.active ? root.pinned : []

    function search(query) {
        const programs = root.programsFor(query);
        const closed = root.closedFor(String(query ?? "").trim());
        if (closed.length === 0)
            return programs;
        const typed = String(query).trim().toLowerCase();
        const first = programs.filter(e => e._nameLower.startsWith(typed));
        return [...first, ...closed, ...programs.filter(e => !first.includes(e))];
    }

    function programsFor(query) {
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
        const found = Apps.search(q);
        const forgiven = out.some(e => e.overridden) ? [] : Find.find(allEntries.filter(e => e.overridden), q, e => `${e.name} ${e.role}`);
        const spelledRight = found.some(e => String(e.name ?? "").toLowerCase().includes(ql));
        for (const rawItem of spelledRight ? [...found, ...forgiven] : [...forgiven, ...found]) {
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

    function launch(appId, another = false) {
        const id = String(appId ?? "");
        if (id === root.closedId) {
            root.closedHost?.open();
            return;
        }
        if (normalizeKey(id) === "muda-settings" && root.sessionHost) {
            root.sessionHost.openSettings("");
            return;
        }
        const entry = DesktopEntries.byId(id) ?? DesktopEntries.heuristicLookup(id);
        if (root.isFiles(entry))
            root.sessionHost.execApp(entry.id === "org.kde.dolphin" ? "dolphin" : "explorer");
        else if (entry)
            Apps.launch(entry, another);
    }

    Connections {
        target: Starting

        function onFailed(name: string, again: var, openly: var): void {
            notices.tell(Tr.tr("%1 did not start").arg(name), Tr.tr("It ended with an error before it showed a window."), "dialog-error", {
                buttons: [["again", Tr.tr("Try again")], ["openly", Tr.tr("See what it says")]],
                pressed: what => what === "openly" ? openly() : again()
            });
        }
    }

    Notices {
        id: notices

        app: Tr.tr("Programs")
    }

    function awaited(): var {
        return Starting.awaited();
    }

    function whose(windowClass: string, among: var): var {
        return Starting.whose(windowClass, among);
    }

    function turned(ids, id) {
        return ids.includes(id) ? ids.filter(other => other !== id) : [...ids, id];
    }

    function toggleFavourite(appId) {
        if (appId)
            GlobalConfig.launcher.favouriteApps = turned(root.pinned, String(appId));
    }

    function toggleBarPin(appId) {
        if (appId)
            root.setBarPins(turned(pinnedBar, String(appId)));
    }

    function setBarPins(ids) {
        root.pins.change({ pinnedBar: ids.map(String) });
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
                if (root.isFiles(entryOf(appId)) && a.id === "new-window")
                    root.sessionHost.execApp("explorer");
                else if (Cards.two)
                    AppRun.start(Cards.wrap(entryOf(appId).id, a.command), "");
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
            Quickshell.execDetached([`${Paths.modules}/store/open`, `remove:${entry.id}`]);
    }

    function findInStore(name: string): void {
        Quickshell.execDetached([`${Paths.modules}/store/open`, `search:${name}`]);
    }

    // The menu of a program: { id: open | action | strong | favourite | bar | key | properties | uninstall, text, icon, on, leaves, run }
    // places: which of "favourite" and "bar" the caller has. leaves: the launcher closes with it
    function menu(appId, places) {
        const entry = entryOf(appId);
        const id = String(appId ?? "");
        const favourite = root.pinned.includes(id);
        const inBar = pinnedBar.includes(id);
        return [
            { id: "open", text: Tr.tr("Open"), leaves: true, run: () => root.launch(id) },
            ...actions(id).map(a => ({ id: "action", text: a.name, icon: a.icon, leaves: true, run: a.run })),
            { id: "strong", text: Tr.tr("Open with the strong graphics card"), leaves: true, run: () => Apps.launch(entry, true, "--strong") },
            { id: "favourite", text: favourite ? Tr.tr("Unpin") : Tr.tr("Pin to the top"), on: favourite, run: () => root.toggleFavourite(id) },
            { id: "bar", text: inBar ? Tr.tr("Unpin from taskbar") : Tr.tr("Pin to taskbar"), on: inBar, run: () => root.toggleBarPin(id) },
            { id: "key", text: Tr.tr("Give it a key"), leaves: true, run: () => root.giveKey(id) },
            { id: "properties", text: Tr.tr("Properties"), leaves: true, run: () => root.showProperties(id) },
            { id: "uninstall", text: Tr.tr("Uninstall"), leaves: true, run: () => root.uninstall(id) }
        ].filter(e => {
            if (["favourite", "bar"].includes(e.id))
                return places.includes(e.id) && id !== root.closedId;
            if (e.id === "key")
                return !root.isGone(id);
            if (e.id === "strong")
                return Cards.two && !root.isOwn(entry) && Cards.wish(entry.id) !== "strong";
            return e.id === "properties" ? entry !== null : e.id !== "uninstall" || !root.isOwn(entry);
        });
    }

    function giveKey(id: string): void {
        root.keysHost.wished = id;
        root.sessionHost.openSettings("program-keys");
    }

    // One file in this program. No shell: the path is one argument
    function openWith(appId, path) {
        const entry = entryOf(appId);
        const file = String(path ?? "");
        if (entry && !entry.runInTerminal && file.startsWith("/"))
            AppRun.start([...Cards.wrap(entry.id, entry.command), file], "");
    }

    // The Properties window of modules/twins
    function showProperties(appId) {
        const entry = entryOf(appId);
        if (entry)
            AppRun.start([`${Paths.modules}/twins/open`, "properties", `app:${entry.id}.desktop`], "");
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

    // Who sent a notice, by the words it says of itself: { name, icon }
    function sender(appName: string, appIcon: string): var {
        const own = [appIcon, appName].filter(n => n.trim() !== "").map(n => root.identity(n)).find(i => i.overridden);
        return { name: own?.name || appName, icon: own?.iconPath || root.iconForAny([appIcon, appName]) };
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
