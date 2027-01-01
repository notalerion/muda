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

    // () => ({ styles: [worn, the one it extends], mode, tokens }), as it is at that moment
    required property var worn
    property var modules: []
    property var notices: []
    property var pendingSettings: ({})

    function take(said: var): void {
        root.modules = said.modules ?? root.modules;
        root.notices = said.notices ?? root.notices;
    }

    function refresh(): void {
        engine.call(["list", "--json"], root.take);
    }

    function change(args: var, worn: var): void {
        const [style, fallback] = worn.styles;
        const options = [["--profile", style], ["--fallback", fallback], ["--mode", worn.mode], ["--tokens-json", JSON.stringify(worn.tokens)]];
        engine.call(args.concat(...options.filter(([, value]) => value)), said => {
            if (!said.ok && !said.needsConsent) {
                const failed = said.error ? [{ module: args[1], error: said.error }] : (said.results ?? []).filter(r => !r.ok && !r.needsConsent);
                failed.forEach(r => console.warn(`[modules] ${args[0]} of ${r.module} failed: ${r.error}`));
            }
            if (said.modules)
                root.take(said);
            else
                root.refresh();
        });
    }

    function setEnabled(name: string, enabled: bool, consentGranted: bool): void {
        change([enabled ? "enable" : "disable", name, "--json", ...(enabled && consentGranted ? ["--consent"] : [])], root.worn());
    }

    // Debounced 300 ms so rapid slider movement runs apply only once the slider rests.
    function setSetting(name: string, key: string, value: var, profileOverride: string): void {
        const args = ["set-setting", name, key, JSON.stringify(value), "--json", ...(profileOverride ? ["--profile-override", profileOverride] : [])];
        pendingSettings = Object.assign({}, pendingSettings, { [`${name}::${profileOverride}::${key}`]: () => change(args, root.worn()) });
        settled.restart();
    }

    function reapplyAll(): void {
        change(["reapply", "--json"], root.worn());
    }

    function startPlain(): void {
        change(["startup", "--json"], root.worn());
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
