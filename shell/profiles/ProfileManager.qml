import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Caelestia

Scope {
    id: root

    required property var services
    required property var bus
    property var engineHosts: ({})

    onEngineHostsChanged: syncEngineHosts()

    readonly property bool active: currentProfile !== ""
    readonly property int switchTimeoutMs: 2000
    readonly property var allowedProfileKeys: ["name", "extends", "mode", "tokens", "look", "slots"]
    readonly property var allowedSlotKeys: ["impl", "tokens"]
    readonly property var allowedSlotMetaKeys: ["scope", "mustMap", "engineHosted"]

    property string currentProfile: ""
    property string stableProfile: ""
    property var currentSpec: null
    property var stableSpec: null
    property var activeSlotNames: []
    property var curtain: null // Curtain.qml, once the first style stands
    property string switchState: "idle"
    property string lastError: ""
    property int switchCount: 0
    property int rollbackCount: 0
    property bool rollingBack: false
    property bool pendingRollbackOnUnlock: false

    property var activeComponents: ({})
    property var activeHostedErrors: ({})
    property var activeSurfaces: ({ perMonitor: ({}), global: ({}) })
    property var pendingTx: null
    property int txSeq: 0
    property bool tokensMissed: false

    onPendingTxChanged: {
        if (!pendingTx && tokensMissed)
            Qt.callLater(refreshTokens);
    }

    // The user's own profiles, styles and slots. Found like ours, win over ours, never written by us.
    readonly property string userRoot: {
        const dir = String(Quickshell.env("MUDA_USER_DIR") || "");
        if (dir !== "")
            return dir.replace(/\/+$/, "");
        const config = String(Quickshell.env("XDG_CONFIG_HOME") || "") || `${Quickshell.env("HOME")}/.config`;
        return `${config.replace(/\/+$/, "")}/muda`;
    }
    // Goes up when a profile or style file comes or goes: read list() again
    property int listRevision: 0

    signal profileCommitted(name: string, fallback: string)
    signal profileUnloaded
    signal roomChanged

    Scope {
        id: surfaceHost
    }

    Component {
        id: fileViewComp

        FileView {
            preload: false
            blockLoading: true
            blockAllReads: true
            printErrors: false
        }
    }

    component Names: FolderListModel {
        showDirs: false
        nameFilters: ["*.json"]
        onCountChanged: root.listRevision += 1

        function names(): list<string> {
            const out = [];
            for (let i = 0; i < count; i++)
                out.push(String(get(i, "fileBaseName")));
            return out;
        }
    }

    Names {
        id: shippedProfiles

        folder: `file://${root.resolveProfilesRoot()}/profiles`
    }

    Names {
        id: shippedStyles

        folder: `file://${root.resolveProfilesRoot()}/styles`
        showDirs: true
        showFiles: false
    }

    Names {
        id: userProfiles
    }

    Process {
        running: true
        command: ["mkdir", "-p", `${root.userRoot}/profiles`, `${root.userRoot}/styles`, `${root.userRoot}/slots`]
        onExited: userProfiles.folder = `file://${root.userRoot}/profiles`
    }

    Component {
        id: writerComp

        FileView {
            preload: false
            blockWrites: true
            atomicWrites: true
            printErrors: false
        }
    }

    property var parts: ({})

    Process {
        id: partFinder

        running: true
        command: ["find", "-L", `${root.resolveProfilesRoot()}/slots`, `${root.userRoot}/slots`, "-mindepth", "3", "-maxdepth", "3", "-name", "Surface.qml"]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = ({});
                const lines = text.trim().split("\n").sort();
                for (let i = 0; i < lines.length; i++) {
                    const [slot, impl] = lines[i].split("/").slice(-3);
                    if (!impl || impl === "broken" || impl === "stalled") // of the tests
                        continue;
                    found[slot] = found[slot] || [];
                    if (!found[slot].includes(impl))
                        found[slot].push(impl);
                }
                if (JSON.stringify(found) !== JSON.stringify(root.parts)) {
                    root.parts = found;
                    root.listRevision += 1;
                }
            }
        }
    }

    // The engine does not clean by itself after a change: the style of before would stay in memory (100 MB and more).
    // Twice: what the first round lets go of is only free in the second. Late enough not to disturb the picture
    Timer {
        id: broom

        property int rounds: 0

        function sweep(): void {
            rounds = 2;
            restart();
        }

        interval: 2500
        onTriggered: {
            CUtils.tidy();
            rounds -= 1;
            if (rounds > 0)
                restart();
        }
    }

    Timer {
        id: watchdogTimer

        interval: root.switchTimeoutMs
        repeat: false
        onTriggered: root.handleWatchdogTimeout()
    }

    Connections {
        target: Quickshell

        function onScreensChanged(): void {
            root.reconcileMonitors();
        }
    }

    Connections {
        target: root.services ? root.services.session : null

        function onLockedChanged(): void {
            if (!root.isSessionLocked() && root.tokensMissed)
                Qt.callLater(root.refreshTokens);
            if (!root.isSessionLocked() && root.pendingRollbackOnUnlock) {
                root.pendingRollbackOnUnlock = false;
                root.runDeferredRollback();
            }
        }
    }

    function isSessionLocked() {
        return Boolean(root.services && root.services.session && root.services.session.locked);
    }

    function runDeferredRollback() {
        if (isSessionLocked())
            return;
        if (stableProfile !== "" && stableSpec !== null) {
            const res = beginSwitch(stableProfile, true, stableSpec);
            if (!res.ok) {
                rollingBack = false;
                watchdogTimer.stop();
                switchState = "error";
            }
        } else {
            unloadProfile();
        }
    }

    function providesSlot(slotName) {
        return activeSlotNames.includes(slotName);
    }

    function resolveProfilesRoot() {
        const envRoot = String(Quickshell.env("MUDA_PROFILES_ROOT") || "");
        if (envRoot !== "")
            return envRoot;
        const localRoot = Quickshell.shellPath("profiles");
        if (readFileSync(`${localRoot}/profiles/default.json`).ok)
            return localRoot;
        return Quickshell.shellPath("../prototype/profiles");
    }

    function componentUrlFor(rootDir, slot, impl) {
        if (rootDir === Quickshell.shellPath("profiles"))
            return Qt.resolvedUrl(`slots/${slot}/${impl}/Surface.qml`);
        return Qt.resolvedUrl(`file://${rootDir}/slots/${slot}/${impl}/Surface.qml`);
    }

    function cloneValue(val) {
        return val === null || val === undefined ? null : JSON.parse(JSON.stringify(val));
    }

    function isPlainObject(val) {
        return val !== null && typeof val === "object" && !Array.isArray(val);
    }

    function isSafeName(value) {
        return typeof value === "string" && /^[a-zA-Z0-9_-]+$/.test(value);
    }

    function readFileSync(filePath) {
        const fv = fileViewComp.createObject(root);
        if (!fv)
            return { ok: false, notFound: false, error: "failed to allocate FileView" };

        let loadErr = "";
        let notFound = false;
        const onFail = err => {
            loadErr = FileViewError.toString(err);
            notFound = err === FileViewError.FileNotFound;
        };
        fv.loadFailed.connect(onFail);
        fv.path = filePath;
        const content = fv.text();
        const loaded = fv.loaded;
        fv.loadFailed.disconnect(onFail);
        fv.destroy();

        if (loadErr !== "")
            return { ok: false, notFound: notFound, error: loadErr };
        if (!loaded && content === "")
            return { ok: false, notFound: false, error: "file not loaded" };
        return { ok: true, text: content };
    }

    // Where a part comes from: the user's folder, ours, or "" when nobody has it
    function partRoot(rootDir, slot, impl) {
        const roots = [userRoot, rootDir];
        for (let i = 0; i < roots.length; i++) {
            if (readFileSync(`${roots[i]}/slots/${slot}/${impl}/Surface.qml`).ok)
                return roots[i];
        }
        return "";
    }

    // Every profile that can be offered, for the settings app
    function list() {
        const rootDir = resolveProfilesRoot();
        const styles = shippedStyles.names();
        const mine = userProfiles.names();
        // Ours without a style folder are test profiles
        const names = shippedProfiles.names().filter(n => (n === "default" || styles.includes(n)) && !mine.includes(n)).concat(mine);
        return names.sort().map(name => {
            const user = mine.includes(name);
            const loaded = loadProfileSpec(name);
            const spec = loaded.ok ? loaded.spec : null;
            const error = loaded.ok ? userPartError(spec) : loaded.error;
            return {
                name: name,
                label: spec ? spec.name : name,
                source: user ? "user" : "shipped",
                state: error === "" ? "ok" : "broken",
                error: error,
                extends: spec ? spec.parentName : "",
                mode: spec ? spec.mode : "",
                tokens: spec ? spec.tokens : ({}),
                slots: spec ? spec.slots : ({}),
                current: name === currentProfile
            };
        });
    }

    // { slot: [implementation, ...] }. Looks again each time; listRevision goes up if that changes it.
    function listSlots() {
        partFinder.running = true;
        return parts;
    }

    property var savedTexts: ({})

    // Saves a profile of the user's own. What it replaces is kept as <name>.json.bak, .bak2 and
    // so on, unless we wrote that ourselves since the start.
    function saveUserProfile(name, text) {
        const fail = error => ({ ok: false, path: "", error: error });
        if (!isSafeName(name))
            return fail(`invalid profile name "${name}"`);
        if (name.toLowerCase() === "none")
            return fail(`"${name}" means no profile, choose another name`);
        if (shippedProfiles.names().includes(name))
            return fail(`"${name}" is a name of ours, choose another`);
        try {
            if (!isPlainObject(JSON.parse(text)))
                return fail("a profile must be a JSON object");
        } catch (e) {
            return fail(`invalid JSON: ${e}`);
        }
        const path = `${userRoot}/profiles/${name}.json`;
        const old = readFileSync(path);
        let error = "";
        if (!old.ok && !old.notFound)
            return fail(old.error);
        if (old.ok && old.text !== text && old.text !== savedTexts[name]) {
            let copy = `${path}.bak`;
            for (let i = 2; !readFileSync(copy).notFound; i++)
                copy = `${path}.bak${i}`;
            error = writeFileSync(copy, old.text);
        }
        if (error === "")
            error = writeFileSync(path, text);
        if (error === "")
            savedTexts[name] = text;
        if (error !== "")
            return fail(error);
        const loaded = loadProfileSpec(name);
        return { ok: true, path: path, error: loaded.ok ? "" : loaded.error };
    }

    function writeFileSync(path, text) {
        const file = writerComp.createObject(root);
        let error = "";
        file.saveFailed.connect(err => error = FileViewError.toString(err));
        file.path = path;
        file.setText(text);
        file.destroy();
        return error;
    }

    // Our parts are tested, the user's are compiled here to find out
    function userPartError(spec) {
        const slots = Object.keys(spec.slots);
        for (let i = 0; i < slots.length; i++) {
            const part = spec.slots[slots[i]];
            if (part.dir !== userRoot)
                continue;
            const comp = Qt.createComponent(componentUrlFor(part.dir, slots[i], part.impl), Component.PreferSynchronous);
            const error = comp.status === Component.Error ? comp.errorString().trim() : "";
            comp.destroy();
            if (error !== "")
                return error;
        }
        return "";
    }

    function loadSlotMeta(rootDir, slot) {
        // Ours first: a user part may not change how a slot of ours works
        let res = readFileSync(`${rootDir}/slots/${slot}/slot.json`);
        if (!res.ok && res.notFound)
            res = readFileSync(`${userRoot}/slots/${slot}/slot.json`);
        if (!res.ok) {
            if (res.notFound)
                return { ok: true, meta: { scope: "perMonitor", mustMap: false, engineHosted: false } };
            return { ok: false, error: `failed reading slots/${slot}/slot.json: ${res.error}` };
        }

        let parsed;
        try {
            parsed = JSON.parse(res.text);
        } catch (e) {
            return { ok: false, error: `invalid JSON in slots/${slot}/slot.json: ${e}` };
        }

        if (!isPlainObject(parsed))
            return { ok: false, error: `slots/${slot}/slot.json must be a JSON object` };

        const keys = Object.keys(parsed);
        for (let i = 0; i < keys.length; i++) {
            if (!allowedSlotMetaKeys.includes(keys[i]))
                return { ok: false, error: `unknown key "${keys[i]}" in slots/${slot}/slot.json` };
        }

        const scope = parsed.scope === undefined ? "perMonitor" : parsed.scope;
        if (scope !== "perMonitor" && scope !== "global")
            return { ok: false, error: `invalid scope "${scope}" in slots/${slot}/slot.json` };

        const mustMap = parsed.mustMap === undefined ? false : parsed.mustMap;
        if (typeof mustMap !== "boolean")
            return { ok: false, error: `mustMap must be boolean in slots/${slot}/slot.json` };

        const engineHosted = parsed.engineHosted === undefined ? false : parsed.engineHosted;
        if (typeof engineHosted !== "boolean")
            return { ok: false, error: `engineHosted must be boolean in slots/${slot}/slot.json` };

        return { ok: true, meta: { scope: scope, mustMap: mustMap, engineHosted: engineHosted } };
    }

    function readRawProfile(rootDir, name, shippedOnly) {
        if (!isSafeName(name))
            return { ok: false, error: `invalid profile name "${name}"` };

        const candidates = [];
        const userDir = Quickshell.env("MUDA_PROFILES_DIR");
        if (userDir && String(userDir).length > 0)
            candidates.push(`${userDir}/${name}.json`);
        if (!shippedOnly)
            candidates.push(`${userRoot}/profiles/${name}.json`);
        candidates.push(`${rootDir}/profiles/${name}.json`);

        let raw = null;
        let fromUser = false;
        let lastReadErr = "profile file not found";
        for (let i = 0; i < candidates.length; i++) {
            const res = readFileSync(candidates[i]);
            if (res.ok) {
                raw = res.text;
                fromUser = candidates[i].startsWith(`${userRoot}/`);
                break;
            }
            lastReadErr = res.error;
            if (!res.notFound)
                break;
        }

        if (raw === null)
            return { ok: false, error: `profile "${name}" not found (${lastReadErr})` };

        let parsed;
        try {
            parsed = JSON.parse(raw);
        } catch (e) {
            return { ok: false, error: `invalid JSON in profile "${name}": ${e}` };
        }

        if (!isPlainObject(parsed))
            return { ok: false, error: `profile "${name}" root must be a JSON object` };

        const keys = Object.keys(parsed);
        for (let i = 0; i < keys.length; i++) {
            if (!allowedProfileKeys.includes(keys[i]))
                console.warn(`[profiles] ignoring unknown key "${keys[i]}" in profile "${name}"`); // from a newer release
        }

        if (parsed.name !== undefined && (typeof parsed.name !== "string" || parsed.name.length === 0))
            return { ok: false, error: `profile "${name}" "name" must be a non-empty string` };

        if (parsed.extends !== undefined && !isSafeName(parsed.extends))
            return { ok: false, error: `profile "${name}" has invalid "extends" value "${parsed.extends}"` };

        if (parsed.mode !== undefined && parsed.mode !== "dark" && parsed.mode !== "light")
            return { ok: false, error: `profile "${name}" has invalid "mode" "${parsed.mode}"` };

        const profileTokens = parsed.tokens === undefined ? ({}) : parsed.tokens;
        if (!isPlainObject(profileTokens))
            return { ok: false, error: `profile "${name}" "tokens" must be a JSON object` };

        const rawSlots = parsed.slots === undefined ? ({}) : parsed.slots;
        if (!isPlainObject(rawSlots))
            return { ok: false, error: `profile "${name}" "slots" must be a JSON object` };

        const slotKeys = Object.keys(rawSlots);
        const validatedSlots = ({});
        for (let i = 0; i < slotKeys.length; i++) {
            const slot = slotKeys[i];
            if (!isSafeName(slot))
                return { ok: false, error: `profile "${name}" has invalid slot name "${slot}"` };
            const entry = rawSlots[slot];
            if (!isPlainObject(entry))
                return { ok: false, error: `profile "${name}" slot "${slot}" must be a JSON object` };

            const entryKeys = Object.keys(entry);
            for (let j = 0; j < entryKeys.length; j++) {
                if (!allowedSlotKeys.includes(entryKeys[j]))
                    console.warn(`[profiles] ignoring unknown key "${entryKeys[j]}" in slot "${slot}" of profile "${name}"`);
            }

            if (entry.impl !== undefined && !isSafeName(entry.impl))
                return { ok: false, error: `profile "${name}" slot "${slot}" has invalid impl "${entry.impl}"` };

            const slotTokens = entry.tokens === undefined ? ({}) : entry.tokens;
            if (!isPlainObject(slotTokens))
                return { ok: false, error: `profile "${name}" slot "${slot}" tokens must be a JSON object` };

            validatedSlots[slot] = {
                impl: entry.impl,
                tokens: slotTokens
            };
        }

        return {
            ok: true,
            raw: {
                name: parsed.name ?? name,
                fromUser: fromUser,
                extendsName: parsed.extends ?? "",
                mode: parsed.mode,
                tokens: profileTokens,
                look: isPlainObject(parsed.look) ? parsed.look : ({}),
                slots: validatedSlots
            }
        };
    }

    function mergeSlotMaps(baseSlots, childSlots) {
        const merged = cloneValue(baseSlots) || ({});
        const keys = Object.keys(childSlots);
        for (let i = 0; i < keys.length; i++) {
            const slot = keys[i];
            const parentEntry = merged[slot];
            const childEntry = childSlots[slot];
            const impl = childEntry.impl !== undefined ? childEntry.impl : (parentEntry ? parentEntry.impl : undefined);
            const sameImpl = parentEntry && parentEntry.impl === impl;
            const tokens = sameImpl
                ? Object.assign({}, parentEntry.tokens, childEntry.tokens)
                : Object.assign({}, childEntry.tokens);
            merged[slot] = {
                impl: impl,
                tokens: tokens
            };
        }
        return merged;
    }

    function mergeLooks(under, over) {
        const out = Object.assign({}, under, over);
        for (const group of ["colours", "accents", "fonts", "shape"])
            out[group] = Object.assign({}, under[group], isPlainObject(over[group]) ? over[group] : {});
        return out;
    }

    function resolveChain(rootDir, name, chain, shippedOnly) {
        const link = shippedOnly ? `${name} (shipped)` : name;
        if (chain.includes(link))
            return { ok: false, error: `profile inheritance cycle: ${chain.concat([link]).join(" -> ")}` };

        const loaded = readRawProfile(rootDir, name, shippedOnly);
        if (!loaded.ok)
            return loaded;

        const raw = loaded.raw;
        let base = { parentName: "", mode: "dark", profileTokens: ({}), look: ({}), rawSlots: ({}) };

        if (raw.extendsName !== "") {
            let parent = resolveChain(rootDir, raw.extendsName, chain.concat([link]), shippedOnly || (raw.fromUser && raw.extendsName === name)); // a user "windows" may extend ours
            if (!parent.ok && !raw.fromUser && !shippedOnly) // ours does not fall with a broken one of the user
                parent = resolveChain(rootDir, raw.extendsName, chain.concat([link]), true);
            if (!parent.ok)
                return parent;
            base = parent.resolved;
        }

        return {
            ok: true,
            resolved: {
                name: raw.name,
                parentName: raw.extendsName !== "" ? raw.extendsName : (base.parentName || ""),
                mode: raw.mode !== undefined ? raw.mode : base.mode,
                profileTokens: Object.assign({}, base.profileTokens, raw.tokens),
                look: mergeLooks(base.look, raw.look),
                rawSlots: mergeSlotMaps(base.rawSlots, raw.slots)
            }
        };
    }

    function loadProfileSpec(name) {
        const rootDir = resolveProfilesRoot();
        const res = resolveChain(rootDir, name, []);
        if (!res.ok)
            return res;

        let resolved = res.resolved;

        if (name !== "default") {
            let defRes = resolveChain(rootDir, "default", []);
            if (!defRes.ok) // a broken default of the user must not take every profile down
                defRes = resolveChain(rootDir, "default", [], true);
            if (!defRes.ok)
                return defRes;
            resolved.look = mergeLooks(defRes.resolved.look, resolved.look);
            const defSlots = defRes.resolved.rawSlots;
            const defKeys = Object.keys(defSlots);
            for (let i = 0; i < defKeys.length; i++) {
                const slot = defKeys[i];
                if (!resolved.rawSlots[slot])
                    resolved.rawSlots[slot] = cloneValue(defSlots[slot]);
            }
        }

        // The accent colour the user chose for this style
        const shippedAccent = String(resolved.profileTokens.accent ?? "");
        const chosenTokens = root.services?.accent?.tokensFor(name) ?? ({});

        const mode = root.services?.profile?.chosen || resolved.mode;
        const slotKeys = Object.keys(resolved.rawSlots).sort();
        if (slotKeys.length === 0)
            return { ok: false, error: `profile "${name}" defines no slots` };

        const finalizedSlots = ({});
        for (let i = 0; i < slotKeys.length; i++) {
            const slot = slotKeys[i];
            const entry = resolved.rawSlots[slot];
            if (!isSafeName(entry.impl))
                return { ok: false, error: `profile "${name}" slot "${slot}" missing valid impl` };

            const metaRes = loadSlotMeta(rootDir, slot);
            if (!metaRes.ok)
                return metaRes;

            const hasHost = Boolean(root.engineHosts && Object.prototype.hasOwnProperty.call(root.engineHosts, slot));
            if (metaRes.meta.engineHosted && !hasHost)
                return { ok: false, error: `slot "${slot}" declares engineHosted but no engine host is registered` };

            const dir = partRoot(rootDir, slot, entry.impl);
            if (dir === "" && !hasHost)
                return { ok: false, error: `profile "${name}": there is no part ${slot}/${entry.impl}` };

            finalizedSlots[slot] = {
                impl: entry.impl,
                dir: dir || rootDir,
                scope: hasHost ? "global" : metaRes.meta.scope,
                mustMap: hasHost ? false : metaRes.meta.mustMap,
                engineHosted: hasHost,
                tokens: Object.assign({ mode: mode }, resolved.profileTokens, entry.tokens, chosenTokens)
            };
        }

        return {
            ok: true,
            spec: {
                name: resolved.name,
                parentName: resolved.parentName || "",
                rootDir: rootDir,
                mode: mode,
                tokens: Object.assign({}, resolved.profileTokens, chosenTokens),
                shippedAccent: shippedAccent,
                look: resolved.look,
                slots: finalizedSlots
            }
        };
    }

    function destroySurface(obj) {
        if (!obj)
            return;
        if (obj.committed !== undefined) {
            try {
                obj.committed = false;
            } catch (e) {}
        }
        if (obj.visible !== undefined) {
            try {
                obj.visible = false;
            } catch (e) {}
        }
        obj.destroy();
    }

    function destroySurfaceSet(surfaceSet) {
        if (!surfaceSet)
            return;
        const monNames = Object.keys(surfaceSet.perMonitor || ({}));
        for (let i = 0; i < monNames.length; i++) {
            const monEntry = surfaceSet.perMonitor[monNames[i]];
            if (!monEntry || !monEntry.slots)
                continue;
            const slots = Object.keys(monEntry.slots);
            for (let j = 0; j < slots.length; j++)
                destroySurface(monEntry.slots[slots[j]]);
        }
        const globalSlots = Object.keys(surfaceSet.global || ({}));
        for (let i = 0; i < globalSlots.length; i++)
            destroySurface(surfaceSet.global[globalSlots[i]]);
    }

    function destroyComponentMap(compMap) {
        if (!compMap)
            return;
        const keys = Object.keys(compMap);
        for (let i = 0; i < keys.length; i++) {
            if (compMap[keys[i]])
                compMap[keys[i]].destroy();
        }
    }

    function clearPendingTx() {
        if (!pendingTx)
            return;
        destroySurfaceSet(pendingTx.surfaces);
        destroyComponentMap(pendingTx.components);
        pendingTx = null;
    }

    function abortPending(txId, reason) {
        if (!pendingTx || pendingTx.id !== txId)
            return;
        const wasRollback = pendingTx.isRollback;
        clearPendingTx();
        watchdogTimer.stop();
        lastError = reason;
        if (!wasRollback)
            rollbackCount += 1;
        if (wasRollback || currentProfile === "") {
            rollingBack = false;
            switchState = currentProfile === "" ? "idle" : "error";
        } else if (allRequiredMapped()) {
            switchState = "ready";
            stableProfile = currentProfile;
            stableSpec = cloneValue(currentSpec);
        } else {
            switchState = "committing";
            watchdogTimer.restart();
        }
        console.warn(`[profiles] switch aborted: ${reason}`);
    }

    function unloadProfile() {
        if (root.services && root.services.session && root.services.session.locked) {
            lastError = "cannot unload profile while session is locked";
            return { ok: false, profile: currentProfile, state: switchState, error: lastError };
        }
        if (pendingTx) {
            clearPendingTx();
            watchdogTimer.stop();
        }
        watchdogTimer.stop();
        if (root.bus)
            root.bus.closeAll("");
        destroySurfaceSet(activeSurfaces);
        destroyComponentMap(activeComponents);
        activeSurfaces = { perMonitor: ({}), global: ({}) };
        activeComponents = ({});
        activeHostedErrors = ({});
        currentSpec = null;
        stableSpec = null;
        currentProfile = "";
        stableProfile = "";
        activeSlotNames = [];
        rollingBack = false;
        switchState = "idle";
        lastError = "";
        if (root.services && root.services.profile)
            root.services.profile.name = "";
            root.services.profile.look = ({});
        if (root.services && root.services.apps && typeof root.services.apps.loadIdentityMap === "function")
            root.services.apps.loadIdentityMap("", "", "");
        root.profileUnloaded();
        broom.sweep();
        return { ok: true, profile: "", state: "idle", error: "" };
    }

    // The normal style is Caelestia itself: the profile "default" only fills gaps of the others, it is no desktop
    function isPlain(name) {
        return name === "" || name === "none" || name === "default";
    }

    function switchProfile(name) {
        if (isPlain(name)) {
            if (root.curtain === null || (currentProfile === "" && !pendingTx) || isSessionLocked())
                return JSON.stringify(unloadProfile());
            root.curtain.raise(() => unloadProfile());
            return JSON.stringify({ ok: true, profile: currentProfile, state: "staging", error: "" });
        }
        return JSON.stringify(beginSwitch(name, false, null));
    }

    function beginSwitch(name, isRollback, overrideSpec) {
        if (!isRollback && root.services && root.services.session && root.services.session.locked) {
            lastError = "cannot switch profile while session is locked";
            console.warn(`[profiles] ${lastError}`);
            return {
                ok: false,
                profile: currentProfile,
                state: switchState,
                error: lastError
            };
        }

        if (pendingTx) {
            clearPendingTx();
            watchdogTimer.stop();
        }

        let spec = overrideSpec ? cloneValue(overrideSpec) : null;
        if (!spec) {
            const loaded = loadProfileSpec(name);
            if (!loaded.ok) {
                lastError = loaded.error;
                if (isRollback) {
                    rollingBack = false;
                    watchdogTimer.stop();
                    switchState = "error";
                } else {
                    rollbackCount += 1;
                }
                console.warn(`[profiles] ${loaded.error}`);
                return {
                    ok: false,
                    profile: currentProfile,
                    state: switchState,
                    error: lastError
                };
            }
            spec = loaded.spec;
        }

        const txId = ++txSeq;
        const tx = {
            id: txId,
            profileName: name,
            spec: spec,
            isRollback: !!isRollback,
            veiled: root.curtain !== null && !isRollback,
            components: ({}),
            hostedErrors: ({}),
            surfaces: { perMonitor: ({}), global: ({}) }
        };
        pendingTx = tx;
        rollingBack = !!isRollback;
        switchState = isRollback ? "rolling_back" : "staging";
        watchdogTimer.restart();

        const slotKeys = Object.keys(tx.spec.slots);
        for (let i = 0; i < slotKeys.length; i++) {
            const slot = slotKeys[i];
            const impl = tx.spec.slots[slot].impl;
            const url = componentUrlFor(tx.spec.slots[slot].dir, slot, impl);
            const comp = Qt.createComponent(url, Component.PreferSynchronous);
            tx.components[slot] = comp;
            if (comp.status === Component.Loading)
                comp.statusChanged.connect(() => evaluatePendingComponents(txId));
        }

        evaluatePendingComponents(txId);

        const ok = (pendingTx !== null && pendingTx.id === txId) || (pendingTx === null && currentProfile === name && switchState !== "error");
        return {
            ok: ok,
            profile: currentProfile,
            state: switchState,
            error: ok ? "" : lastError
        };
    }

    function evaluatePendingComponents(txId) {
        if (!pendingTx || pendingTx.id !== txId)
            return;

        const tx = pendingTx;
        const slotKeys = Object.keys(tx.spec.slots);
        for (let i = 0; i < slotKeys.length; i++) {
            const slot = slotKeys[i];
            const slotSpec = tx.spec.slots[slot];
            const comp = tx.components[slot];
            if (!comp) {
                if (slotSpec.engineHosted)
                    continue;
                abortPending(txId, `missing component for slot "${slot}"`);
                return;
            }
            if (comp.status === Component.Error) {
                const errStr = `QML error in ${slot}/${slotSpec.impl}: ${comp.errorString().trim()}`;
                if (slotSpec.engineHosted) {
                    tx.hostedErrors[slot] = errStr;
                    comp.destroy();
                    tx.components[slot] = null;
                    continue;
                }
                abortPending(txId, errStr);
                return;
            }
            if (comp.status === Component.Loading)
                return;
            if (comp.status !== Component.Ready) {
                if (slotSpec.engineHosted) {
                    tx.hostedErrors[slot] = `unexpected component status ${comp.status} for slot "${slot}"`;
                    comp.destroy();
                    tx.components[slot] = null;
                    continue;
                }
                abortPending(txId, `unexpected component status ${comp.status} for slot "${slot}"`);
                return;
            }
        }

        if (tx.veiled)
            root.curtain.raise(() => {
                watchdogTimer.restart();
                stageAndCommit(txId);
            });
        else
            stageAndCommit(txId);
    }

    function instantiateSlot(slot, slotSpec, comp, screen) {
        const obj = comp.createObject(surfaceHost, {
            screen: screen,
            tokens: slotSpec.tokens,
            services: root.services,
            bus: root.bus,
            committed: false
        });
        if (!obj || obj.surfaceReady !== true) {
            destroySurface(obj);
            const where = screen ? screen.name : "global";
            return { ok: false, error: `failed to create ${slot}/${slotSpec.impl} on ${where}` };
        }
        if (obj.reportedExclusiveZoneChanged)
            obj.reportedExclusiveZoneChanged.connect(root.roomChanged);
        return { ok: true, obj: obj };
    }

    function surfaceMustMap(slotSpec, obj) {
        return Boolean((slotSpec && slotSpec.mustMap) || (obj && obj.mustMap === true));
    }

    function syncEngineHosts() {
        if (!currentSpec)
            return;
        const hostKeys = Object.keys(root.engineHosts || ({}));
        for (let i = 0; i < hostKeys.length; i++) {
            const slot = hostKeys[i];
            const host = root.engineHosts[slot];
            if (!host || !host.applyPart)
                continue;
            const slotSpec = currentSpec.slots[slot];
            if (slotSpec && slotSpec.engineHosted)
                host.applyPart(activeComponents[slot] || null, slotSpec.impl, slotSpec.tokens, activeHostedErrors[slot] || "");
            else
                host.applyPart(null, "", ({}), "");
        }
    }

    function stageAndCommit(txId) {
        if (!pendingTx || pendingTx.id !== txId)
            return;

        if (isSessionLocked()) {
            abortPending(txId, "cannot commit profile switch while session is locked");
            return;
        }

        const tx = pendingTx;
        const slotKeys = Object.keys(tx.spec.slots);
        const screens = Quickshell.screens;

        for (let i = 0; i < screens.length; i++) {
            const scr = screens[i];
            tx.surfaces.perMonitor[scr.name] = { screen: scr, slots: ({}) };
        }

        for (let i = 0; i < slotKeys.length; i++) {
            const slot = slotKeys[i];
            const slotSpec = tx.spec.slots[slot];
            if (slotSpec.engineHosted)
                continue;
            const comp = tx.components[slot];

            if (slotSpec.scope === "global") {
                const built = instantiateSlot(slot, slotSpec, comp, null);
                if (!built.ok) {
                    abortPending(txId, built.error);
                    return;
                }
                tx.surfaces.global[slot] = built.obj;
            } else {
                for (let j = 0; j < screens.length; j++) {
                    const scr = screens[j];
                    const built = instantiateSlot(slot, slotSpec, comp, scr);
                    if (!built.ok) {
                        abortPending(txId, built.error);
                        return;
                    }
                    tx.surfaces.perMonitor[scr.name].slots[slot] = built.obj;
                }
            }
        }

        const oldSurfaces = activeSurfaces;
        const oldComponents = activeComponents;
        const isRollback = tx.isRollback;

        if (root.bus)
            root.bus.closeAll("");

        destroySurfaceSet(oldSurfaces);

        activeSurfaces = tx.surfaces;
        activeComponents = tx.components;
        activeHostedErrors = tx.hostedErrors;
        currentSpec = tx.spec;
        currentProfile = tx.profileName;
        activeSlotNames = slotKeys.slice().sort();
        pendingTx = null;

        if (root.services && root.services.profile) {
            root.services.profile.look = currentSpec.look;
            root.services.profile.name = currentProfile;
            root.services.profile.mode = currentSpec.mode;
        }
        if (root.services && root.services.apps && typeof root.services.apps.loadIdentityMap === "function")
            root.services.apps.loadIdentityMap(currentProfile === "default" ? "" : currentProfile, currentSpec.parentName === "default" ? "" : (currentSpec.parentName || ""), currentSpec.rootDir || "");

        const monNames = Object.keys(activeSurfaces.perMonitor);
        for (let i = 0; i < monNames.length; i++) {
            const monEntry = activeSurfaces.perMonitor[monNames[i]];
            const slots = Object.keys(monEntry.slots);
            for (let j = 0; j < slots.length; j++) {
                const slot = slots[j];
                const obj = monEntry.slots[slot];
                if (surfaceMustMap(currentSpec.slots[slot], obj) && obj.backingWindowVisibleChanged)
                    obj.backingWindowVisibleChanged.connect(root.checkCommittedReady);
                obj.committed = true;
            }
        }

        const globalSlots = Object.keys(activeSurfaces.global);
        for (let i = 0; i < globalSlots.length; i++) {
            const slot = globalSlots[i];
            const obj = activeSurfaces.global[slot];
            if (surfaceMustMap(currentSpec.slots[slot], obj) && obj.backingWindowVisibleChanged)
                obj.backingWindowVisibleChanged.connect(root.checkCommittedReady);
            obj.committed = true;
        }

        syncEngineHosts();
        destroyComponentMap(oldComponents);

        if (!isRollback) {
            switchCount += 1;
            lastError = "";
        }

        root.profileCommitted(currentProfile, currentSpec.parentName || "");
        broom.sweep();
        switchState = "committing";
        checkCommittedReady();
    }

    function allRequiredMapped() {
        if (!currentSpec)
            return false;

        const monNames = Object.keys(activeSurfaces.perMonitor || ({}));
        for (let i = 0; i < monNames.length; i++) {
            const monEntry = activeSurfaces.perMonitor[monNames[i]];
            if (!monEntry || !monEntry.slots)
                continue;
            const slots = Object.keys(monEntry.slots);
            for (let j = 0; j < slots.length; j++) {
                const slot = slots[j];
                const obj = monEntry.slots[slot];
                if (surfaceMustMap(currentSpec.slots[slot], obj) && !obj.backingWindowVisible)
                    return false;
            }
        }

        const globalSlots = Object.keys(activeSurfaces.global || ({}));
        for (let i = 0; i < globalSlots.length; i++) {
            const slot = globalSlots[i];
            const obj = activeSurfaces.global[slot];
            if (surfaceMustMap(currentSpec.slots[slot], obj) && !obj.backingWindowVisible)
                return false;
        }

        return true;
    }

    function checkCommittedReady() {
        if (switchState !== "committing")
            return;

        if (!allRequiredMapped())
            return;

        watchdogTimer.stop();
        rollingBack = false;
        switchState = "ready";
        stableProfile = currentProfile;
        stableSpec = cloneValue(currentSpec);
    }

    function handleWatchdogTimeout() {
        if (pendingTx) {
            abortPending(pendingTx.id, `switch to "${pendingTx.profileName}" timed out after ${switchTimeoutMs} ms`);
            return;
        }

        if (switchState === "committing") {
            const failedName = currentProfile;
            if (rollingBack) {
                rollingBack = false;
                lastError = `rollback to "${failedName}" did not map within ${switchTimeoutMs} ms`;
                switchState = "error";
                console.warn(`[profiles] ${lastError}`);
                return;
            }
            lastError = `profile "${failedName}" did not map within ${switchTimeoutMs} ms`;
            rollbackCount += 1;
            console.warn(`[profiles] ${lastError}`);
            if (isSessionLocked()) {
                pendingRollbackOnUnlock = true;
                switchState = "error";
                return;
            }
            if (stableProfile !== "" && stableSpec !== null) {
                const res = beginSwitch(stableProfile, true, stableSpec);
                if (!res.ok) {
                    rollingBack = false;
                    watchdogTimer.stop();
                    switchState = "error";
                }
            } else {
                const unloadRes = unloadProfile();
                if (!unloadRes.ok)
                    switchState = "error";
            }
        }
    }

    // New tokens for the parts that are on screen, without building them again
    function refreshTokens() {
        if (!currentSpec)
            return;
        // Light, dark or the accent changed at a moment when the parts may not be touched: made up for afterwards
        tokensMissed = Boolean(pendingTx) || isSessionLocked();
        if (tokensMissed)
            return;
        const loaded = loadProfileSpec(currentProfile);
        if (!loaded.ok)
            return;
        const next = Object.assign({}, currentSpec, { tokens: loaded.spec.tokens, slots: Object.assign({}, currentSpec.slots) });
        for (const slot of Object.keys(next.slots)) {
            if (loaded.spec.slots[slot]?.impl === next.slots[slot].impl)
                next.slots[slot] = Object.assign({}, next.slots[slot], { tokens: loaded.spec.slots[slot].tokens });
        }
        if (stableProfile === currentProfile)
            stableSpec = next;
        currentSpec = next;
        const sets = [activeSurfaces.global, ...Object.values(activeSurfaces.perMonitor).map(m => m.slots)];
        for (const surfaces of sets) {
            for (const slot of Object.keys(surfaces)) {
                if (surfaces[slot])
                    surfaces[slot].tokens = next.slots[slot].tokens;
            }
        }
        syncEngineHosts();
    }

    function reconcileMonitors() {
        if (!currentSpec)
            return;

        const liveByName = ({});
        const screens = Quickshell.screens;
        for (let i = 0; i < screens.length; i++)
            liveByName[screens[i].name] = screens[i];

        const existingNames = Object.keys(activeSurfaces.perMonitor || ({}));
        for (let i = 0; i < existingNames.length; i++) {
            const name = existingNames[i];
            const entry = activeSurfaces.perMonitor[name];
            if (!liveByName[name] || entry.screen !== liveByName[name]) {
                const slots = Object.keys(entry.slots || ({}));
                for (let j = 0; j < slots.length; j++)
                    destroySurface(entry.slots[slots[j]]);
                delete activeSurfaces.perMonitor[name];
                if (root.bus)
                    root.bus.closeAll(name);
            }
        }

        const slotKeys = Object.keys(currentSpec.slots);
        const liveNames = Object.keys(liveByName);
        for (let i = 0; i < liveNames.length; i++) {
            const name = liveNames[i];
            if (activeSurfaces.perMonitor[name])
                continue;

            const scr = liveByName[name];
            const createdSlots = ({});
            let failed = false;

            for (let j = 0; j < slotKeys.length; j++) {
                const slot = slotKeys[j];
                const slotSpec = currentSpec.slots[slot];
                if (slotSpec.scope === "global" || slotSpec.engineHosted)
                    continue;
                const comp = activeComponents[slot];
                if (!comp)
                    continue;
                const built = instantiateSlot(slot, slotSpec, comp, scr);
                if (!built.ok) {
                    lastError = built.error;
                    console.warn(`[profiles] hotplug surface error: ${built.error}`);
                    failed = true;
                    break;
                }
                createdSlots[slot] = built.obj;
            }

            if (failed) {
                const partialKeys = Object.keys(createdSlots);
                for (let j = 0; j < partialKeys.length; j++)
                    destroySurface(createdSlots[partialKeys[j]]);
                continue;
            }

            const committedKeys = Object.keys(createdSlots);
            for (let j = 0; j < committedKeys.length; j++) {
                const slot = committedKeys[j];
                const obj = createdSlots[slot];
                if (surfaceMustMap(currentSpec.slots[slot], obj) && obj.backingWindowVisibleChanged)
                    obj.backingWindowVisibleChanged.connect(root.checkCommittedReady);
                obj.committed = true;
            }

            activeSurfaces.perMonitor[name] = { screen: scr, slots: createdSlots };
        }

        checkCommittedReady();
    }

    function describeSurface(slot, obj) {
        if (!obj)
            return { loaded: false };
        const slotSpec = currentSpec && currentSpec.slots ? currentSpec.slots[slot] : null;
        return {
            impl: slotSpec ? slotSpec.impl : "",
            namespace: obj.surfaceNamespace !== undefined ? String(obj.surfaceNamespace) : "",
            loaded: true,
            visible: Boolean(obj.visible),
            backingWindowVisible: Boolean(obj.backingWindowVisible),
            mustMap: surfaceMustMap(slotSpec, obj),
            exclusiveZone: obj.reportedExclusiveZone !== undefined ? Number(obj.reportedExclusiveZone) : 0
        };
    }

    function statusJson() {
        const monitors = ({});
        const monNames = Object.keys(activeSurfaces.perMonitor || ({})).sort();
        for (let i = 0; i < monNames.length; i++) {
            const name = monNames[i];
            const entry = activeSurfaces.perMonitor[name];
            const surfaces = ({});
            const slots = Object.keys(entry.slots || ({})).sort();
            for (let j = 0; j < slots.length; j++)
                surfaces[slots[j]] = describeSurface(slots[j], entry.slots[slots[j]]);

            monitors[name] = {
                width: entry.screen ? entry.screen.width : 0,
                height: entry.screen ? entry.screen.height : 0,
                surfaces: surfaces
            };
        }

        const globals = ({});
        const globalSlots = Object.keys(activeSurfaces.global || ({})).sort();
        for (let i = 0; i < globalSlots.length; i++)
            globals[globalSlots[i]] = describeSurface(globalSlots[i], activeSurfaces.global[globalSlots[i]]);

        const hostKeys = Object.keys(root.engineHosts || ({})).sort();
        for (let i = 0; i < hostKeys.length; i++) {
            const slot = hostKeys[i];
            const host = root.engineHosts[slot];
            if (!host)
                continue;
            globals[slot] = {
                impl: String(host.activeImpl || ""),
                hosted: true,
                loaded: Boolean(host.ready),
                usingBuiltinFallback: Boolean(host.usingBuiltinFallback),
                error: String(host.lastError || "")
            };
        }

        return JSON.stringify({
            profile: currentProfile,
            active: root.active,
            mode: currentSpec ? currentSpec.mode : "",
            locked: Boolean(root.services && root.services.session && root.services.session.locked),
            stableProfile: stableProfile,
            slots: activeSlotNames,
            state: switchState,
            lastError: lastError,
            switchCount: switchCount,
            rollbackCount: rollbackCount,
            monitors: monitors,
            global: globals
        });
    }
}
