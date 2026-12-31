// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "services"

// Engine-owned module manager (docs/MODULES.md).
// Delegates discovery, validation, swap rollback, and hook execution to modules_engine.py
// so the shell and `muda doctor` share one implementation. Never exposed to slot parts.
Scope {
    id: root

    property var modules: []
    property var notices: []
    property var pendingSettings: ({})

    function dressed(args: var, profileName: var, modeName: var, tokens: var): var {
        const options = [["--profile", profileName], ["--mode", modeName], ["--tokens-json", tokens && typeof tokens === "object" ? JSON.stringify(tokens) : ""]];
        return args.concat(...options.filter(([, value]) => value).map(([name, value]) => [name, String(value)]));
    }

    function refresh(profileName: var, modeName: var): void {
        engine.call(dressed(["list", "--json"], profileName, modeName), said => {
            root.modules = said.modules ?? root.modules;
            root.notices = said.notices ?? root.notices;
        });
    }

    function change(args: var, profileName: var, modeName: var, tokens: var): void {
        engine.call(dressed(args, profileName, modeName, tokens), said => {
            if (!said.ok && !said.needsConsent) {
                const failed = said.error ? [{ module: args[1], error: said.error }] : (said.results ?? []).filter(r => !r.ok && !r.needsConsent);
                failed.forEach(r => console.warn(`[modules] ${args[0]} of ${r.module} failed: ${r.error}`));
            }
            root.refresh();
        });
    }

    function setEnabled(name: string, enabled: bool, consentGranted: bool, profileName: var, modeName: var, tokens: var): void {
        change([enabled ? "enable" : "disable", name, "--json", ...(enabled && consentGranted ? ["--consent"] : [])], profileName, modeName, tokens);
    }

    // Debounced 300 ms so rapid slider movement runs apply only once the slider rests.
    function setSetting(name: string, key: string, value: var, profileOverride: string, profileName: var, modeName: var, tokens: var): void {
        const args = ["set-setting", name, key, JSON.stringify(value), "--json", ...(profileOverride ? ["--profile-override", profileOverride] : [])];
        pendingSettings = Object.assign({}, pendingSettings, { [`${name}::${profileOverride}::${key}`]: () => change(args, profileName, modeName, tokens) });
        settled.restart();
    }

    function reapplyAll(profileName: var, modeName: var, tokens: var): void {
        change(["reapply", "--json"], profileName, modeName, tokens);
    }

    function startup(profileName: var, modeName: var, tokens: var): void {
        change(["startup", "--json"], profileName, modeName, tokens);
    }

    Timer {
        id: settled

        interval: 300
        onTriggered: {
            const changes = Object.values(root.pendingSettings);
            root.pendingSettings = ({});
            changes.forEach(put => put());
        }
    }

    HelperProcess {
        id: engine

        script: `file://${String(Quickshell.env("MUDA_MODULES_ENGINE") || "").trim() || Quickshell.shellPath("profiles/modules_engine.py")}`
        repeats: true
    }
}
