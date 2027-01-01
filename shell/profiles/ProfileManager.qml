// SPDX-License-Identifier: GPL-3.0-or-later
// The change from one style to another: its parts are compiled and built, then they take the place of the old ones at
// once. A style that does not stand gives the place back to the last one that did
import QtQuick
import Quickshell
import qs.utils
import "profileRules.js" as Rules

Scope {
    id: root

    required property ProfileFiles files
    required property var services
    required property var bus
    property var engineHosts: ({})
    property var curtain: null // Curtain.qml, once the first style stands

    property var worn: root.bare()
    property var pending: null
    property var stable: null
    property string switchState: "idle"
    property string lastError: ""
    property bool rollBackOnUnlock: false
    property bool tokensMissed: false

    readonly property bool active: root.currentProfile !== ""
    readonly property string currentProfile: root.worn.profile
    readonly property var currentSpec: root.worn.spec
    readonly property var activeSlotNames: Object.keys(root.currentSpec?.slots ?? ({}))
    readonly property string stableProfile: root.stable?.profile ?? ""
    readonly property bool locked: Boolean(root.services?.session?.locked)

    signal profileCommitted
    signal profileUnloaded
    signal roomChanged
    signal tokensRefreshed

    onEngineHostsChanged: root.syncEngineHosts()
    onPendingChanged: {
        if (!root.pending && root.tokensMissed)
            Qt.callLater(root.refreshTokens);
    }
    onLockedChanged: {
        if (root.locked)
            return;
        if (root.tokensMissed)
            Qt.callLater(root.refreshTokens);
        if (root.rollBackOnUnlock) {
            root.rollBackOnUnlock = false;
            root.rollBack();
        }
    }

    Scope {
        id: surfaceHost
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (isOpen) {
                Broom.opened();
                root.buildAsked(slot, screenName);
            } else
                Broom.closed();
        }
    }

    Connections {
        target: Quickshell

        function onScreensChanged(): void {
            root.reconcileMonitors();
        }
    }

    Timer {
        id: deadline

        interval: 2000
        onTriggered: root.giveUp()
    }

    function bare(profile = "", spec = null, isRollback = false): var {
        return { profile, spec, isRollback, components: ({}), hostedErrors: ({}), surfaces: { perMonitor: ({}), global: ({}) } };
    }

    function providesSlot(slot: string): bool {
        return root.activeSlotNames.includes(slot);
    }

    // The normal style is Caelestia itself: the profile "default" only fills gaps of the others, it is no desktop
    function isPlain(name: string): bool {
        return ["", "none", "default"].includes(name);
    }

    function answer(ok: bool): var {
        return { ok: ok, profile: root.currentProfile, state: root.switchState, error: ok ? "" : root.lastError };
    }

    function fail(reason: string): void {
        root.lastError = reason;
        console.warn(`[profiles] ${reason}`);
    }

    function switchProfile(name: string): var {
        if (root.locked) {
            root.fail("cannot change the style while the session is locked");
            return root.answer(false);
        }
        if (root.isPlain(name)) {
            if (root.curtain === null || (!root.active && !root.pending))
                return root.unloadProfile();
            root.dropPending();
            root.curtain.raise(() => {
                const aNewerWish = root.pending;
                if (!aNewerWish)
                    root.unloadProfile();
            });
            return { ok: true, profile: root.currentProfile, state: "staging", error: "" };
        }
        const { spec, error } = root.files.load(name);
        if (spec)
            return root.begin(root.bare(name, spec));
        root.fail(error);
        return root.answer(false);
    }

    function rollBack(): void {
        if (root.stable)
            root.begin(root.bare(root.stable.profile, root.stable.spec, true));
        else
            root.unloadProfile();
    }

    function unloadProfile(): var {
        if (root.locked) {
            root.fail("cannot unload the style while the session is locked");
            return root.answer(false);
        }
        root.dropPending();
        root.bus.closeAll("");
        const old = root.worn;
        root.destroyParts(old);
        root.stable = null;
        root.worn = root.bare();
        root.switchState = "idle";
        root.lastError = "";
        root.services.profile.name = "";
        root.services.profile.look = ({});
        root.services.apps.loadIdentityMap("", "");
        root.profileUnloaded();
        Broom.sweep();
        return root.answer(true);
    }

    function begin(next: var): var {
        root.dropPending();
        root.pending = next;
        root.switchState = next.isRollback ? "rolling_back" : "staging";
        for (const slot of Object.keys(next.spec.slots).filter(s => !next.spec.slots[s].whenOpened)) {
            const component = Qt.createComponent(next.spec.slots[slot].url, Component.PreferSynchronous);
            next.components[slot] = component;
            if (component.status === Component.Loading)
                component.statusChanged.connect(() => root.whenCompiled(next));
        }
        root.whenCompiled(next);
        const stands = root.pending === null && root.currentProfile === next.profile && root.switchState !== "error";
        return root.answer(root.pending === next || stands);
    }

    function whenCompiled(next: var): void {
        if (root.pending !== next)
            return;
        const components = Object.values(next.components);
        if (components.some(c => c?.status === Component.Loading)) {
            deadline.restart();
            return;
        }
        for (const slot of Object.keys(next.components)) {
            const component = next.components[slot];
            if (!component || component.status === Component.Ready)
                continue;
            const error = `QML error in ${slot}/${next.spec.slots[slot].impl}: ${component.errorString().trim()}`;
            if (!next.spec.slots[slot].engineHosted) {
                root.abort(next, error);
                return;
            }
            next.hostedErrors[slot] = error;
            next.components[slot] = null;
            component.destroy();
        }
        deadline.stop();
        if (root.curtain && !next.isRollback)
            root.curtain.raise(() => root.stageAndCommit(next));
        else
            root.stageAndCommit(next);
    }

    function stageAndCommit(next: var): void {
        if (root.pending !== next)
            return;
        try {
            Rules.must(!root.locked, "cannot change the style while the session is locked");
            for (const screen of Quickshell.screens)
                root.buildScreen(next, screen);
            root.buildParts(next, null, next.surfaces.global);
        } catch (e) {
            root.abort(next, e.message);
            return;
        }
        const old = root.worn;
        root.bus.closeAll("");
        root.destroySurfaces(old);
        root.worn = next;
        root.pending = null;
        root.tellServices(next);
        for (const { slot, part } of root.partsOf(next))
            root.commitPart(slot, part);
        root.syncEngineHosts();
        root.destroyComponents(old);
        if (!next.isRollback)
            root.lastError = "";
        root.profileCommitted();
        Broom.sweep();
        root.awaitMapped();
    }

    function tellServices(style: var): void {
        const { profile, apps } = root.services;
        const withIdentities = name => name === "default" ? "" : name;
        profile.look = style.spec.look;
        profile.name = style.profile;
        profile.mode = style.spec.mode;
        apps.loadIdentityMap(withIdentities(style.profile), withIdentities(style.spec.parentName));
    }

    function buildScreen(style: var, screen: ShellScreen): void {
        const parts = ({});
        style.surfaces.perMonitor[screen.name] = { screen: screen, slots: parts };
        root.buildParts(style, screen, parts);
    }

    function buildParts(style: var, screen: ShellScreen, into: var): void {
        for (const slot of Object.keys(style.spec.slots)) {
            const { impl, scope, engineHosted, tokens } = style.spec.slots[slot];
            if (!style.components[slot] || slot in into || engineHosted || (scope === "global") !== (screen === null))
                continue;
            const part = style.components[slot].createObject(surfaceHost, { screen: screen, tokens: tokens, services: root.services, bus: root.bus, committed: false });
            into[slot] = part;
            Rules.must(part?.surfaceReady === true, `failed to create ${slot}/${impl} on ${screen?.name ?? "global"}`);
            part.reportedExclusiveZoneChanged?.connect(root.roomChanged);
        }
    }

    function buildAsked(slot: string, screenName: string): void {
        const style = root.worn;
        if (!style.spec?.slots[slot]?.whenOpened || style.components[slot])
            return;
        const component = Qt.createComponent(style.spec.slots[slot].url, Component.PreferSynchronous);
        style.components[slot] = component;
        if (component.status === Component.Loading)
            component.statusChanged.connect(() => root.addAsked(slot, screenName, component));
        else
            root.addAsked(slot, screenName, component);
    }

    function addAsked(slot: string, screenName: string, component: Component): void {
        const { perMonitor, global } = root.worn.surfaces;
        const places = [...Object.values(perMonitor).map(m => ({ screen: m.screen, into: m.slots })), { screen: null, into: global }];
        try {
            Rules.must(component.status === Component.Ready, component.errorString().trim());
            for (const { screen, into } of places)
                root.buildParts(root.worn, screen, into);
            for (const { into } of places.filter(p => p.into[slot]))
                root.commitPart(slot, into[slot]);
        } catch (e) {
            for (const { into } of places) {
                root.destroyPart(into[slot]);
                delete into[slot];
            }
            delete root.worn.components[slot];
            component.destroy();
            root.fail(`${slot} did not open: ${e.message}`);
            root.bus.close(slot, screenName);
        }
    }

    function commitPart(slot: string, part: var): void {
        if (root.mustMap(slot, part))
            part.backingWindowVisibleChanged?.connect(root.checkMapped);
        part.committed = true;
    }

    function mustMap(slot: string, part: var): bool {
        return Boolean(root.worn.spec?.slots[slot]?.mustMap) || part.mustMap === true;
    }

    function awaitMapped(): void {
        root.switchState = "committing";
        deadline.restart();
        root.checkMapped();
    }

    function checkMapped(): void {
        const mapped = ({ slot, part }) => !root.mustMap(slot, part) || part.backingWindowVisible;
        if (root.switchState !== "committing" || !root.partsOf(root.worn).every(mapped))
            return;
        deadline.stop();
        root.stable = { profile: root.currentProfile, spec: root.currentSpec };
        root.switchState = "ready";
    }

    function abort(next: var, reason: string): void {
        if (root.pending !== next)
            return;
        root.dropPending();
        root.fail(reason);
        if (!root.active)
            root.switchState = "idle";
        else if (next.isRollback)
            root.switchState = "error";
        else
            root.awaitMapped();
    }

    function giveUp(): void {
        const waited = `within ${deadline.interval} ms`;
        if (root.pending) {
            root.abort(root.pending, `the parts of "${root.pending.profile}" did not load ${waited}`);
            return;
        }
        if (root.switchState !== "committing")
            return;
        root.fail(`${root.worn.isRollback ? "rollback to" : "profile"} "${root.currentProfile}" did not map ${waited}`);
        root.switchState = "error";
        if (root.worn.isRollback)
            return;
        if (root.locked)
            root.rollBackOnUnlock = true;
        else
            root.rollBack();
    }

    function dropPending(): void {
        deadline.stop();
        const dropped = root.pending;
        root.pending = null;
        if (dropped)
            root.destroyParts(dropped);
    }

    function partsOf(style: var): var {
        const screens = [...Object.values(style.surfaces.perMonitor).map(m => m.slots), style.surfaces.global];
        return [].concat(...screens.map(slots => Object.keys(slots).map(slot => ({ slot: slot, part: slots[slot] }))));
    }

    function destroyParts(style: var): void {
        root.destroySurfaces(style);
        root.destroyComponents(style);
    }

    function destroySurfaces(style: var): void {
        for (const { part } of root.partsOf(style))
            root.destroyPart(part);
    }

    function destroyComponents(style: var): void {
        for (const component of Object.values(style.components))
            component?.destroy();
    }

    function destroyPart(part: var): void {
        for (const shown of ["committed", "visible"]) {
            try {
                if (part?.[shown] !== undefined)
                    part[shown] = false;
            } catch (thePartDecidesItself) {}
        }
        part?.destroy();
    }

    function syncEngineHosts(): void {
        if (!root.worn.spec)
            return;
        for (const slot of Object.keys(root.engineHosts)) {
            const part = root.worn.spec.slots[slot];
            root.engineHosts[slot]?.applyPart(root.worn.components[slot] ?? null, part?.impl ?? "", part?.tokens ?? ({}), root.worn.hostedErrors[slot] ?? "");
        }
    }

    function refreshTokens(): void {
        if (!root.worn.spec)
            return;
        root.tokensMissed = Boolean(root.pending) || root.locked;
        if (root.tokensMissed)
            return;
        const spec = root.files.inChosenColours(root.worn.profile, root.worn.spec);
        if (root.stableProfile === root.currentProfile)
            root.stable = { profile: root.currentProfile, spec: spec };
        root.worn = Object.assign({}, root.worn, { spec: spec });
        for (const { slot, part } of root.partsOf(root.worn))
            part.tokens = spec.slots[slot].tokens;
        root.syncEngineHosts();
        root.tokensRefreshed();
    }

    function reconcileMonitors(): void {
        if (!root.worn.spec)
            return;
        const known = root.worn.surfaces.perMonitor;
        for (const name of Object.keys(known).filter(n => !Quickshell.screens.includes(known[n].screen)))
            root.dropScreen(name);
        for (const screen of Quickshell.screens.filter(s => !known[s.name])) {
            try {
                root.buildScreen(root.worn, screen);
                for (const slot of Object.keys(known[screen.name].slots))
                    root.commitPart(slot, known[screen.name].slots[slot]);
            } catch (e) {
                root.fail(`a new screen: ${e.message}`);
                root.dropScreen(screen.name);
            }
        }
        root.checkMapped();
    }

    function dropScreen(name: string): void {
        const known = root.worn.surfaces.perMonitor;
        Object.values(known[name].slots).forEach(root.destroyPart);
        delete known[name];
        root.bus.closeAll(name);
    }

    function status(): var {
        const partStatus = (slot, part) => ({
                impl: root.currentSpec?.slots[slot]?.impl ?? "",
                namespace: String(part.surfaceNamespace ?? ""),
                loaded: true,
                visible: Boolean(part.visible),
                backingWindowVisible: Boolean(part.backingWindowVisible),
                mustMap: root.mustMap(slot, part),
                exclusiveZone: Number(part.reportedExclusiveZone ?? 0)
            });
        const hostStatus = (slot, host) => ({
                impl: String(host.activeImpl || ""),
                hosted: true,
                loaded: Boolean(host.ready),
                usingBuiltinFallback: Boolean(host.usingBuiltinFallback),
                error: String(host.lastError || "")
            });
        const each = (from, make) => {
            const made = ({});
            for (const name of Object.keys(from).filter(n => from[n]).sort())
                made[name] = make(name, from[name]);
            return made;
        };
        const { perMonitor, global } = root.worn.surfaces;
        return {
            profile: root.currentProfile,
            active: root.active,
            mode: root.currentSpec?.mode ?? "",
            locked: root.locked,
            stableProfile: root.stableProfile,
            slots: root.activeSlotNames,
            state: root.switchState,
            lastError: root.lastError,
            monitors: each(perMonitor, (_, { screen, slots }) => ({
                        width: screen?.width ?? 0,
                        height: screen?.height ?? 0,
                        surfaces: each(slots, partStatus)
                    })),
            global: Object.assign(each(global, partStatus), each(root.engineHosts, hostStatus))
        };
    }
}
