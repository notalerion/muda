// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Engine-owned module manager (docs/MODULES.md).
// Delegates discovery, validation, swap rollback, and hook execution to modules_engine.py
// so the shell and `muda doctor` share one implementation. Never exposed to slot parts.
Scope {
    id: root

    property var modules: []
    property var notices: []
    property string lastError: ""
    property bool busy: runner.running

    property var queue: []
    property var activeJob: null
    property var pendingSettings: ({})

    signal actionFinished(result: var)
    signal consentRequired(moduleName: string, userFiles: var)

    function resolveEngineScript() {
        const envPath = String(Quickshell.env("MUDA_MODULES_ENGINE") || "").trim();
        if (envPath !== "")
            return envPath;
        return Quickshell.shellPath("profiles/modules_engine.py");
    }

    function enqueueJob(kind, args, refreshAfter) {
        const next = queue.slice();
        next.push({
            kind: kind,
            args: args,
            refreshAfter: Boolean(refreshAfter)
        });
        queue = next;
        if (!runner.running)
            startNextJob();
    }

    function startNextJob() {
        if (runner.running || queue.length === 0)
            return;
        const next = queue.slice();
        const job = next.shift();
        queue = next;
        activeJob = job;
        runner.stdoutBuf = "";
        runner.stderrBuf = "";
        runner.command = ["python3", resolveEngineScript()].concat(job.args);
        runner.running = true;
    }

    function refresh(profileName, modeName) {
        const args = ["list", "--json"];
        if (profileName)
            args.push("--profile", String(profileName));
        if (modeName)
            args.push("--mode", String(modeName));
        enqueueJob("list", args, false);
    }

    function setEnabled(name, enabled, consentGranted, profileName, modeName, tokensObj) {
        const args = [enabled ? "enable" : "disable", String(name ?? ""), "--json"];
        if (enabled && consentGranted)
            args.push("--consent");
        if (profileName)
            args.push("--profile", String(profileName));
        if (modeName)
            args.push("--mode", String(modeName));
        if (tokensObj && typeof tokensObj === "object")
            args.push("--tokens-json", JSON.stringify(tokensObj));
        enqueueJob(enabled ? "enable" : "disable", args, true);
    }

    // Debounced 300 ms so rapid slider movement runs apply only once the slider rests.
    function setSetting(name, key, value, profileOverride, profileName, modeName, tokensObj) {
        const mapKey = `${name}::${profileOverride || ""}::${key}`;
        const next = Object.assign({}, pendingSettings);
        next[mapKey] = {
            name: String(name ?? ""),
            key: String(key ?? ""),
            value: value,
            profileOverride: String(profileOverride ?? ""),
            profileName: String(profileName ?? ""),
            modeName: String(modeName ?? ""),
            tokensObj: tokensObj
        };
        pendingSettings = next;
        settingDebounceTimer.restart();
    }

    function flushPendingSettings() {
        const items = pendingSettings;
        pendingSettings = ({});
        const keys = Object.keys(items);
        for (let i = 0; i < keys.length; i++) {
            const it = items[keys[i]];
            const args = ["set-setting", it.name, it.key, JSON.stringify(it.value), "--json"];
            if (it.profileOverride !== "")
                args.push("--profile-override", it.profileOverride);
            if (it.profileName !== "")
                args.push("--profile", it.profileName);
            if (it.modeName !== "")
                args.push("--mode", it.modeName);
            if (it.tokensObj && typeof it.tokensObj === "object")
                args.push("--tokens-json", JSON.stringify(it.tokensObj));
            enqueueJob("set-setting", args, true);
        }
    }

    function reapplyAll(profileName, modeName, tokensObj) {
        const args = ["reapply", "--json"];
        if (profileName)
            args.push("--profile", String(profileName));
        if (modeName)
            args.push("--mode", String(modeName));
        if (tokensObj && typeof tokensObj === "object")
            args.push("--tokens-json", JSON.stringify(tokensObj));
        enqueueJob("reapply", args, true);
    }

    function startup(profileName, modeName, tokensObj) {
        const args = ["startup", "--json"];
        if (profileName)
            args.push("--profile", String(profileName));
        if (modeName)
            args.push("--mode", String(modeName));
        if (tokensObj && typeof tokensObj === "object")
            args.push("--tokens-json", JSON.stringify(tokensObj));
        enqueueJob("startup", args, true);
    }

    Timer {
        id: settingDebounceTimer

        interval: 300
        repeat: false
        onTriggered: root.flushPendingSettings()
    }

    Process {
        id: runner

        property string stdoutBuf: ""
        property string stderrBuf: ""

        stdout: SplitParser {
            splitMarker: ""
            onRead: data => {
                runner.stdoutBuf += data;
            }
        }

        stderr: SplitParser {
            splitMarker: ""
            onRead: data => {
                runner.stderrBuf += data;
            }
        }

        onExited: code => {
            const job = root.activeJob;
            root.activeJob = null;
            let parsed = null;
            try {
                parsed = JSON.parse(runner.stdoutBuf.trim() || "{}");
            } catch (e) {
                parsed = { ok: false, error: runner.stderrBuf.trim() || `modules_engine exited ${code}` };
            }

            if (job && job.kind === "list") {
                if (Array.isArray(parsed.modules))
                    root.modules = parsed.modules;
                if (Array.isArray(parsed.notices))
                    root.notices = parsed.notices;
            } else if (job) {
                if (parsed.needsConsent) {
                    root.consentRequired(String(parsed.module ?? ""), parsed.userFiles ?? []);
                } else if (!parsed.ok && parsed.error) {
                    root.lastError = String(parsed.error);
                    console.warn(`[modules] ${job.kind} of ${job.args[1]} failed: ${root.lastError}`);
                } else if (!parsed.ok && Array.isArray(parsed.results)) {
                    parsed.results.filter(r => !r.ok && !r.needsConsent).forEach(r => console.warn(`[modules] ${job.kind} of ${r.module} failed: ${r.error}`));
                } else if (parsed.ok) {
                    root.lastError = "";
                }
                root.actionFinished(parsed);
                if (job.refreshAfter)
                    root.refresh("", "");
            }

            root.startNextJob();
        }
    }
}
