import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    required property var services
    required property var bus
    property var engineHosts: ({})

    readonly property int switchTimeoutMs: 2000
    readonly property var allowedProfileKeys: ["name", "extends", "mode", "tokens", "look", "slots"]
    readonly property var allowedSlotKeys: ["impl", "tokens"]
    readonly property var allowedSlotMetaKeys: ["scope", "mustMap", "engineHosted"]

    property string currentProfile: ""
    property string stableProfile: ""
    property var currentSpec: null
    property var stableSpec: null
    property var activeSlotNames: []
    property string switchState: "idle"
    property string lastError: ""
    property int switchCount: 0
    property int rollbackCount: 0
    property bool rollingBack: false

    // activeSurfaces = { perMonitor: { [screenName]: { screen, slots: { [slot]: obj } } }, global: { [slot]: obj } }
    property var activeComponents: ({})
    property var activeSurfaces: ({ perMonitor: ({}), global: ({}) })
    property var pendingTx: null
    property int txSeq: 0

    signal profileCommitted(name: string, fallback: string)
    signal profileUnloaded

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

    function isSessionLocked() {
        if (root.services && root.services.session && root.services.session.syncTestLock)
            root.services.session.syncTestLock();
        return Boolean(root.services && root.services.session && root.services.session.locked);
    }

    function providesSlot(slotName) {
        return activeSlotNames.includes(slotName);
    }

    function testSlotsToOpen(profileName) {
        const raw = String(Quickshell.env("MUDA_TEST_OPEN_SLOTS") || "");
        if (raw === "")
            return [];
        const result = [];
        const parts = raw.split(",");
        for (let i = 0; i < parts.length; i++) {
            const pair = parts[i].trim();
            const sep = pair.indexOf(":");
            if (sep <= 0)
                continue;
            const prof = pair.slice(0, sep).trim();
            const slot = pair.slice(sep + 1).trim();
            if (prof === profileName && slot !== "")
                result.push(slot);
        }
        return result;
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
            return { ok: false, error: "failed to allocate FileView" };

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

    function loadSlotMeta(slot) {
        const metaPath = Quickshell.shellPath(`slots/${slot}/slot.json`);
        const res = readFileSync(metaPath);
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

    function readRawProfile(name) {
        if (!isSafeName(name))
            return { ok: false, error: `invalid profile name "${name}"` };

        const candidates = [];
        const userDir = Quickshell.env("MUDA_PROFILES_DIR");
        if (userDir && String(userDir).length > 0)
            candidates.push(`${userDir}/${name}.json`);
        candidates.push(Quickshell.shellPath(`profiles/${name}.json`));

        let raw = null;
        let lastReadErr = "profile file not found";
        for (let i = 0; i < candidates.length; i++) {
            const res = readFileSync(candidates[i]);
            if (res.ok) {
                raw = res.text;
                break;
            }
            lastReadErr = res.error;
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
                return { ok: false, error: `unknown key "${keys[i]}" in profile "${name}"` };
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
                    return { ok: false, error: `unknown key "${entryKeys[j]}" in slot "${slot}" of profile "${name}"` };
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
                extendsName: parsed.extends ?? "",
                mode: parsed.mode,
                tokens: profileTokens,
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

    function resolveChain(name, chain) {
        if (chain.includes(name))
            return { ok: false, error: `profile inheritance cycle: ${chain.concat([name]).join(" -> ")}` };

        const loaded = readRawProfile(name);
        if (!loaded.ok)
            return loaded;

        const raw = loaded.raw;
        let base = { mode: "dark", profileTokens: ({}), rawSlots: ({}) };

        if (raw.extendsName !== "") {
            const parent = resolveChain(raw.extendsName, chain.concat([name]));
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
                rawSlots: mergeSlotMaps(base.rawSlots, raw.slots)
            }
        };
    }

    function loadProfileSpec(name) {
        const res = resolveChain(name, []);
        if (!res.ok)
            return res;

        let resolved = res.resolved;

        // Missing slots fall back to the default profile.
        if (name !== "default") {
            const defRes = resolveChain("default", []);
            if (!defRes.ok)
                return defRes;
            const defSlots = defRes.resolved.rawSlots;
            const defKeys = Object.keys(defSlots);
            for (let i = 0; i < defKeys.length; i++) {
                const slot = defKeys[i];
                if (!resolved.rawSlots[slot])
                    resolved.rawSlots[slot] = cloneValue(defSlots[slot]);
            }
        }

        const slotKeys = Object.keys(resolved.rawSlots).sort();
        if (slotKeys.length === 0)
            return { ok: false, error: `profile "${name}" defines no slots` };

        const finalizedSlots = ({});
        for (let i = 0; i < slotKeys.length; i++) {
            const slot = slotKeys[i];
            const entry = resolved.rawSlots[slot];
            if (!isSafeName(entry.impl))
                return { ok: false, error: `profile "${name}" slot "${slot}" missing valid impl` };

            const metaRes = loadSlotMeta(slot);
            if (!metaRes.ok)
                return metaRes;

            const hasHost = Boolean(root.engineHosts && root.engineHosts[slot]);
            if (metaRes.meta.engineHosted && !hasHost)
                return { ok: false, error: `slot "${slot}" declares engineHosted but no engine host is registered` };

            finalizedSlots[slot] = {
                impl: entry.impl,
                scope: hasHost ? "global" : metaRes.meta.scope,
                mustMap: hasHost ? false : metaRes.meta.mustMap,
                engineHosted: hasHost,
                tokens: Object.assign({ mode: resolved.mode }, resolved.profileTokens, entry.tokens)
            };
        }

        return {
            ok: true,
            spec: {
                name: resolved.name,
                parentName: resolved.parentName || "",
                mode: resolved.mode,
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
            switchState = "error";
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

    function switchProfile(name) {
        return JSON.stringify(beginSwitch(name, false, null));
    }

    function beginSwitch(name, isRollback, overrideSpec) {
        if (root.services && root.services.session && root.services.session.syncTestLock)
            root.services.session.syncTestLock();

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
            const url = Qt.resolvedUrl(`slots/${slot}/${impl}/Surface.qml`);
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
        return { ok: true, obj: obj };
    }

    function surfaceMustMap(slotSpec, obj) {
        return Boolean((slotSpec && slotSpec.mustMap) || (obj && obj.mustMap === true));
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

        // Unload old surfaces before mapping new ones so exclusive zones never stack.
        destroySurfaceSet(oldSurfaces);

        activeSurfaces = tx.surfaces;
        activeComponents = tx.components;
        currentSpec = tx.spec;
        currentProfile = tx.profileName;
        activeSlotNames = slotKeys.slice().sort();
        pendingTx = null;

        if (root.services && root.services.profile) {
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

        const hostKeys = Object.keys(root.engineHosts || ({}));
        for (let i = 0; i < hostKeys.length; i++) {
            const slot = hostKeys[i];
            const host = root.engineHosts[slot];
            if (!host || !host.applyPart)
                continue;
            const slotSpec = currentSpec.slots[slot];
            if (slotSpec && slotSpec.engineHosted)
                host.applyPart(activeComponents[slot] || null, slotSpec.impl, slotSpec.tokens, tx.hostedErrors[slot] || "");
            else
                host.applyPart(null, "", ({}), "");
        }

        const autoOpen = testSlotsToOpen(currentProfile);
        for (let i = 0; i < autoOpen.length; i++) {
            const slot = autoOpen[i];
            if (currentSpec.slots[slot] && currentSpec.slots[slot].scope === "global") {
                root.bus.open(slot, "");
            } else {
                for (let j = 0; j < monNames.length; j++)
                    root.bus.open(slot, monNames[j]);
            }
        }

        destroyComponentMap(oldComponents);

        if (!isRollback) {
            switchCount += 1;
            lastError = "";
        }

        root.profileCommitted(currentProfile, currentSpec.parentName || "");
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
                switchState = "error";
            }
        }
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
        const autoOpen = testSlotsToOpen(currentProfile);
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

            for (let j = 0; j < autoOpen.length; j++) {
                const slot = autoOpen[j];
                if (createdSlots[slot])
                    root.bus.open(slot, name);
            }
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
        if (root.services && root.services.session && root.services.session.syncTestLock)
            root.services.session.syncTestLock();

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
