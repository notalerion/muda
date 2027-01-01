// SPDX-License-Identifier: GPL-3.0-or-later
// The files of the styles, ours and the user's: which there are, what one of them says, and saving one of the user's.
// Theirs are found like ours, win over ours and are written only when they save one
// From: ProfileManager.qml, which did this beside changing the style

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Models
import "profileRules.js" as Rules

Scope {
    id: root

    property var services: null
    property var hostedSlots: []

    readonly property string shippedRoot: String(Quickshell.env("MUDA_PROFILES_ROOT") || "") || Quickshell.shellPath("../prototype/profiles")
    readonly property string userRoot: {
        const config = String(Quickshell.env("XDG_CONFIG_HOME") || "") || `${Quickshell.env("HOME")}/.config`;
        const own = String(Quickshell.env("MUDA_USER_DIR") || "") || `${config.replace(/\/+$/, "")}/muda`;
        return own.replace(/\/+$/, "");
    }

    property int listRevision: 0
    property var parts: ({})
    property var savedTexts: ({})

    component Names: FileSystemModel {
        filter: FileSystemModel.Files
        nameFilters: ["*.json"]
        onEntriesChanged: root.listRevision += 1

        function names(): list<string> {
            return Array.from(entries, entry => entry.baseName);
        }
    }

    Names {
        id: shippedProfiles

        path: `${root.shippedRoot}/profiles`
    }

    Names {
        id: shippedStyles

        path: `${root.shippedRoot}/styles`
        filter: FileSystemModel.Dirs
        nameFilters: []
    }

    Names {
        id: userProfiles
    }

    Process {
        running: true
        command: ["mkdir", "-p", `${root.userRoot}/profiles`, `${root.userRoot}/styles`, `${root.userRoot}/slots`]
        onExited: userProfiles.path = `${root.userRoot}/profiles`
    }

    Process {
        id: partFinder

        command: ["find", "-L", `${root.shippedRoot}/slots`, `${root.userRoot}/slots`, "-mindepth", "3", "-maxdepth", "3", "-name", "Surface.qml"]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = ({});
                for (const line of text.trim().split("\n").sort()) {
                    const [slot, impl] = line.split("/").slice(-3);
                    if (impl)
                        found[slot] = [...new Set([...(found[slot] ?? []), impl])];
                }
                if (JSON.stringify(found) === JSON.stringify(root.parts))
                    return;
                root.parts = found;
                root.listRevision += 1;
            }
        }
    }

    Component {
        id: reader

        FileView {
            preload: false
            blockLoading: true
            blockAllReads: true
            printErrors: false
        }
    }

    Component {
        id: writer

        FileView {
            preload: false
            blockWrites: true
            atomicWrites: true
            printErrors: false
        }
    }

    function read(path: string): var {
        const file = reader.createObject(root);
        let failure = null;
        file.loadFailed.connect(error => failure = error);
        file.path = path;
        const text = file.text();
        const loaded = file.loaded || text !== "";
        file.destroy();
        if (failure !== null)
            return { ok: false, notFound: failure === FileViewError.FileNotFound, error: FileViewError.toString(failure) };
        return loaded ? { ok: true, text: text } : { ok: false, notFound: false, error: "file not loaded" };
    }

    function write(path: string, text: string): string {
        const file = writer.createObject(root);
        let error = "";
        file.saveFailed.connect(why => error = FileViewError.toString(why));
        file.path = path;
        file.setText(text);
        file.destroy();
        return error;
    }

    function profileText(name: string, shippedOnly: bool): var {
        Rules.must(Rules.isSafeName(name), `invalid profile name "${name}"`);
        const folders = [String(Quickshell.env("MUDA_PROFILES_DIR") || ""), shippedOnly ? "" : `${root.userRoot}/profiles`, `${root.shippedRoot}/profiles`];
        let file = null;
        for (const folder of folders.filter(f => f !== "")) {
            file = root.read(`${folder}/${name}.json`);
            if (file.ok)
                return { text: file.text, fromUser: `${folder}/`.startsWith(`${root.userRoot}/`) };
            if (!file.notFound)
                break;
        }
        throw new Error(`profile "${name}" not found (${file.error})`);
    }

    function slotMeta(slot: string): var {
        const oursFirst = [root.shippedRoot, root.userRoot];
        let file = null;
        for (const top of oursFirst) {
            file = root.read(`${top}/slots/${slot}/slot.json`);
            if (file.ok)
                return Rules.slotMeta(file.text, slot);
            Rules.must(file.notFound, `failed reading slots/${slot}/slot.json: ${file.error}`);
        }
        return Rules.slotMeta("{}", slot);
    }

    function partUrl(folder: string, slot: string, impl: string): string {
        return `file://${folder}/slots/${slot}/${impl}/Surface.qml`;
    }

    function partSpec(name: string, slot: string, impl: var): var {
        Rules.must(Rules.isSafeName(impl), `profile "${name}" slot "${slot}" missing valid impl`);
        const meta = root.slotMeta(slot);
        const hosted = root.hostedSlots.includes(slot);
        Rules.must(hosted || !meta.engineHosted, `slot "${slot}" declares engineHosted but no engine host is registered`);
        const folder = [root.userRoot, root.shippedRoot].find(top => root.read(`${top}/slots/${slot}/${impl}/Surface.qml`).ok);
        Rules.must(hosted || folder, `profile "${name}": there is no part ${slot}/${impl}`);
        return {
            impl: impl,
            url: root.partUrl(folder ?? root.shippedRoot, slot, impl),
            fromUser: folder === root.userRoot,
            scope: hosted ? "global" : meta.scope,
            mustMap: !hosted && meta.mustMap,
            engineHosted: hosted,
            whenOpened: !hosted && meta.whenOpened && folder !== root.userRoot
        };
    }

    function specOf(name: string): var {
        const own = Rules.complete(name, root.profileText);
        const slots = ({});
        for (const slot of Object.keys(own.slots).sort())
            slots[slot] = root.partSpec(name, slot, own.slots[slot].impl);
        Rules.must(Object.keys(slots).length > 0, `profile "${name}" defines no slots`);
        return root.inChosenColours(name, {
            shipped: own,
            name: own.name,
            parentName: own.extends,
            rootDir: root.shippedRoot,
            shippedAccent: String(own.tokens.accent ?? ""),
            look: own.look,
            slots: slots
        });
    }

    function inChosenColours(name: string, spec: var): var {
        const shipped = spec.shipped;
        const mode = root.services?.profile?.chosen || shipped.mode;
        const own = root.services?.accent?.tokensFor(name) ?? ({});
        const chosen = Object.assign({}, own, root.services?.access?.highContrast.tokensFor(mode, own.accent ?? shipped.tokens.accent, own.glass));
        const slots = ({});
        for (const slot of Object.keys(spec.slots))
            slots[slot] = Object.assign({}, spec.slots[slot], { tokens: Object.assign({ mode: mode }, shipped.tokens, shipped.slots[slot].tokens, chosen) });
        return Object.assign({}, spec, { mode: mode, tokens: Object.assign({}, shipped.tokens, chosen), slots: slots });
    }

    function load(name: string): var {
        try {
            return { spec: root.specOf(name), error: "" };
        } catch (e) {
            return { spec: null, error: e.message };
        }
    }

    function compileUserParts(spec: var): string {
        for (const part of Object.values(spec.slots).filter(p => p.fromUser)) {
            const component = Qt.createComponent(part.url, Component.PreferSynchronous);
            const error = component.status === Component.Error ? component.errorString().trim() : "";
            component.destroy();
            if (error !== "")
                return error;
        }
        return "";
    }

    function list(): var {
        const styles = ["default", ...shippedStyles.names()];
        const mine = userProfiles.names();
        const oursWithStyle = shippedProfiles.names().filter(name => styles.includes(name) && !mine.includes(name));
        return [...oursWithStyle, ...mine].sort().map(name => {
            const { spec, error } = root.load(name);
            const wrong = spec ? root.compileUserParts(spec) : error;
            return {
                name: name,
                label: spec?.name ?? name,
                source: mine.includes(name) ? "user" : "shipped",
                state: wrong === "" ? "ok" : "broken",
                error: wrong,
                extends: spec?.parentName ?? "",
                mode: spec?.mode ?? "",
                tokens: spec?.tokens ?? ({}),
                slots: spec?.slots ?? ({})
            };
        });
    }

    function listSlots(): var {
        partFinder.running = true;
        return root.parts;
    }

    function keepCopy(path: string, text: string): string {
        let copy = `${path}.bak`;
        for (let i = 2; !root.read(copy).notFound; i++)
            copy = `${path}.bak${i}`;
        return root.write(copy, text);
    }

    function save(name: string, text: string): var {
        const path = `${root.userRoot}/profiles/${name}.json`;
        try {
            Rules.must(Rules.isSafeName(name), `invalid profile name "${name}"`);
            Rules.must(name.toLowerCase() !== "none", `"${name}" means no profile, choose another name`);
            Rules.must(!shippedProfiles.names().includes(name), `"${name}" is a name of ours, choose another`);
            Rules.parse(text, "a profile");
            const old = root.read(path);
            Rules.must(old.ok || old.notFound, old.error);
            const byHand = old.ok && old.text !== text && old.text !== root.savedTexts[name];
            const error = (byHand ? root.keepCopy(path, old.text) : "") || root.write(path, text);
            Rules.must(error === "", error);
        } catch (e) {
            return { ok: false, path: "", error: e.message };
        }
        root.savedTexts[name] = text;
        return { ok: true, path: path, error: root.load(name).error };
    }
}
