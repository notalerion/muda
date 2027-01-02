pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Models
import Caelestia.Config
import qs.modules.launcher.services
import qs.pieces
import qs.services
import qs.utils
import Caelestia.I18n
import "programRoles.js" as Roles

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
        return Roles.keyOf(id) !== "muda-settings" && !ProgramFiles.byId(id);
    }

    readonly property AppIcons icons: Icons.apps
    property string mode: "dark"
    onModeChanged: icons.mode = mode

    property var lastStyles: ["", ""]
    property var roles: ({})
    property int identityRevision: 0
    readonly property var memory: ({ table: Roles.tableOf({}, () => false), identities: new Map(), entries: new Map() })

    Connections {
        target: root.icons

        function onIndexChanged(): void {
            root.renew();
        }
    }

    Connections {
        target: ProgramFiles

        function onRevisionChanged(): void {
            root.renew();
        }
    }

    FileView {
        id: styleFile

        preload: false
        blockLoading: true
        blockAllReads: true
        printErrors: false
    }

    function renew(): void {
        root.memory.table = Roles.tableOf(root.roles, id => ProgramFiles.byId(id) !== null);
        root.memory.identities.clear();
        root.identityRevision += 1;
    }

    function readNow(path: string): var {
        styleFile.path = path;
        styleFile.reload();
        return Json.read(styleFile.text(), null, path);
    }

    // The user picked another program for a job
    function reloadChoice(): void {
        root.loadIdentityMap(...root.lastStyles);
    }

    function loadIdentityMap(style: string, fallback: string): void {
        root.lastStyles = [style, fallback];
        const styles = [fallback, style].filter((name, i, all) => name !== "" && all.indexOf(name) === i);
        const own = `${Paths.own}/modules/apps`;
        const read = folder => styles.map(name => root.readNow(`${folder}/styles/${name}.json`));
        const shipped = read(`${Paths.modules}/apps`).reduce(Roles.laidOver, {});
        if (styles.length > 0 && Object.keys(shipped).length === 0)
            console.warn(`[apps] nothing for ${styles.join(", ")} in ${Paths.modules}/apps/styles: programs keep their own names and icons`);
        root.roles = styles.length === 0 ? {} : Roles.chosenFirst(read(own).reduce(Roles.laidOver, shipped), root.readNow(`${own}/choice.json`));
        root.renew();
        icons.use(styles[0] ?? "", root.roles);
    }

    function installedForRole(role: string): string {
        const _ = root.identityRevision;
        return ProgramFiles.byId(root.memory.table.roles.get(role)?.first ?? "")?.id ?? "";
    }

    function identity(appId: var): var {
        const _ = root.identityRevision;
        const id = String(appId ?? "").trim();
        if (id === root.closedId)
            return { role: "closed", name: root.closedEntry?.name ?? "", origName: "", icon: "", iconPath: root.closedEntry?.iconPath ?? root.icons.generic, overridden: true };
        const known = root.memory.identities;
        if (!known.has(id)) {
            if (known.size >= 512)
                known.clear();
            known.set(id, root.identityOf(id));
        }
        return known.get(id);
    }

    function identityOf(id: string): var {
        const entry = Roles.keyOf(id) === "muda" ? null : root.entryOf(id); // else the phone window of Muda is found
        const own = entry ?? root.ownWindows[Roles.keyOf(id)];
        const worn = Roles.roleOf(root.memory.table, id, entry?.id);
        const origName = own?.name ?? id;
        const icon = worn?.icon.trim() ? worn.icon : own?.icon ?? "";
        return {
            role: worn?.role ?? "",
            name: worn?.name.trim() ? worn.name : origName,
            origName: origName,
            icon: icon,
            iconPath: icons.classIcon(id) || icons.icon(icon),
            overridden: Boolean(worn?.name.trim() || worn?.icon.trim())
        };
    }

    function formatTitle(appId: var, windowTitle: var): string {
        const title = String(windowTitle ?? "").trim();
        const { role, name, origName } = root.identity(appId);
        const worn = root.memory.table.roles.get(role);
        if (title === "" || !worn?.name.trim())
            return title || name;
        return Roles.titleOf(title, [origName, ...[appId, ...worn.wmClasses, ...worn.desktopIds].map(Roles.stemOf)], name);
    }

    // Without a style nothing writes menu entries for them (modules/apps/apply.py)
    readonly property var ownWindows: ({
        "muda-settings": root.ownSettings,
        "muda-notepad": { name: Tr.tr("Notepad"), icon: "accessories-text-editor" },
        "muda-calculator": { name: Tr.tr("Calculator"), icon: "accessories-calculator" },
        "muda-task-manager": { name: Tr.tr("Task Manager"), icon: "utilities-system-monitor" },
        "muda-services": { name: Tr.tr("Services"), icon: "preferences-system-services" },
        "muda-traffic": { name: Tr.tr("Network Traffic"), icon: "preferences-system-network" },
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
        const _ = root.identityRevision;
        const listed = root.active ? Array.from(Apps.list) : [];
        const withoutOurs = root.active && !listed.some(e => Roles.keyOf(e.id) === "muda-settings");
        const before = root.memory.entries;
        const all = listed.concat(withoutOurs ? [root.ownSettings] : []).map(e => root.entryFor(e, before.get(e.id)));
        root.memory.entries = new Map(all.map(e => [e.id, e]));
        return all;
    }

    function entryFor(listed: var, before: var): var {
        const { name, icon, iconPath, role, overridden } = root.identity(listed.id);
        const entry = {
            id: listed.id, name, icon, iconPath, role, overridden,
            comment: listed.comment,
            genericName: listed.genericName,
            categories: String(listed.categories).split(/[ ,;]+/).filter(Boolean),
            frequency: listed.frequency ?? 0
        };
        return before && Object.keys(entry).every(key => String(entry[key]) === String(before[key])) ? before : entry;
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

    function search(query: var): var {
        const said = String(query ?? "").trim();
        const typed = said.toLowerCase();
        const programs = said === "" ? root.entries : root.programsFor(said);
        const closed = root.closedFor(said);
        if (closed.length === 0)
            return programs;
        const begins = e => e.name.toLowerCase().startsWith(typed);
        return [...programs.filter(begins), ...closed, ...programs.filter(e => !begins(e))];
    }

    function programsFor(typed: string): var {
        const low = typed.toLowerCase();
        const has = text => text.toLowerCase().includes(low);
        const worn = root.entries.filter(e => e.overridden);
        const named = worn.filter(e => has(e.name) || has(e.role) || has(Roles.stemOf(e.id)));
        const ours = root.entries.filter(e => low.length > 1 && Roles.keyOf(e.id) === "muda-settings" && !named.includes(e)
            && `${e.name} ${root.ownSettings.genericName}`.toLowerCase().split(" ").some(w => w.startsWith(low)));
        const first = [...ours, ...named];
        const found = Apps.search(typed);
        const alike = first.some(e => e.overridden) ? [] : Find.find(worn, typed, e => `${e.name} ${e.role}`);
        const own = found.map(e => root.memory.entries.get(e.id) ?? root.entryFor(e, null));
        return [...new Set(found.some(e => has(e.name)) ? [...first, ...own, ...alike] : [...first, ...alike, ...own])];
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
        if (Roles.keyOf(id) === "muda-settings" && root.sessionHost) {
            root.sessionHost.openSettings("");
            return;
        }
        const entry = ProgramFiles.heuristicLookup(id);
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
        return id === "" ? null : ProgramFiles.heuristicLookup(id) ?? ProgramFiles.byId(icons.idOf(id));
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
                else
                    AppRun.start(Cards.wrap(entryOf(appId).id, a.command), entryOf(appId).workingDirectory);
            }
        }));
    }

    function isOwn(entry) {
        return !entry || Roles.keyOf(entry.id).startsWith("muda") || root.isFiles(entry);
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
        const pinsIn = place => places.includes(place) && id !== root.closedId;
        const foreign = !root.isOwn(entry);
        return [
            { id: "open", fits: true, text: Tr.tr("Open"), leaves: true, run: () => root.launch(id) },
            ...actions(id).map(a => ({ id: "action", fits: true, text: a.name, icon: a.icon, leaves: true, run: a.run })),
            { id: "strong", fits: Cards.two && foreign && Cards.wish(entry.id) !== "strong", text: Tr.tr("Open with the strong graphics card"), leaves: true, run: () => Apps.launch(entry, true, "--strong") },
            { id: "favourite", fits: pinsIn("favourite"), text: favourite ? Tr.tr("Unpin") : Tr.tr("Pin to the top"), on: favourite, run: () => root.toggleFavourite(id) },
            { id: "bar", fits: pinsIn("bar"), text: inBar ? Tr.tr("Unpin from taskbar") : Tr.tr("Pin to taskbar"), on: inBar, run: () => root.toggleBarPin(id) },
            { id: "key", fits: !root.isGone(id), text: Tr.tr("Give it a key"), leaves: true, run: () => root.giveKey(id) },
            { id: "properties", fits: entry !== null, text: Tr.tr("Properties"), leaves: true, run: () => root.showProperties(id) },
            { id: "uninstall", fits: foreign, text: Tr.tr("Uninstall"), leaves: true, run: () => root.uninstall(id) }
        ].filter(row => row.fits);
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
