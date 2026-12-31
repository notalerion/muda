pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import Caelestia.Config

// Starts the user's programs. They get the environment of the session, not ours.
Singleton {
    id: root

    // {"NAME": "value" or null (unset)}: set by whoever starts the shell with folders of its own
    readonly property var environment: {
        // `muda` sets this one for the shell only
        const own = { MALLOC_CONF: null, SHLVL: null, MUDA_FETCH_SHOWN: null };
        // The clock of the system is in UTC on purpose: only the shell knows the local time
        if (Quickshell.env("MUDA_ZONE"))
            Object.assign(own, { TZ: null, MUDA_ZONE: null });
        try {
            return Object.assign(own, JSON.parse(String(Quickshell.env("MUDA_APP_ENV") || "{}")));
        } catch (e) {
            console.warn("[AppRun] MUDA_APP_ENV is not JSON");
            return own;
        }
    }

    // kind (terminal, explorer, audio, playback) -> commands, best first
    readonly property var others: {
        try {
            const out = {};
            for (const role of Object.values(JSON.parse(programs.text()).roles)) {
                if (role.kind)
                    out[role.kind] = role.programs.map(p => p.run).filter(Boolean);
            }
            return out;
        } catch (e) {
            console.warn("[AppRun] assets/programs.json cannot be read");
            return {};
        }
    }

    FileView {
        id: programs

        path: `${Quickshell.shellDir}/assets/programs.json`
        blockLoading: true
    }

    function start(command: var, directory: var): void {
        const context = {
            // A group of its own: it lives on when the shell ends, and does not count as its memory
            command: [`${Quickshell.shellDir}/assets/run-app.sh`, ...command],
            environment: root.environment
        };
        if (directory)
            context.workingDirectory = String(directory);
        Quickshell.execDetached(context);
    }

    // Whoever shows a sentence that names this command offers the button that does it
    function needsRootCopy(text: string): bool {
        return text.includes("muda root-copy");
    }

    function rootCopy(): void {
        root.start([`${Quickshell.env("MUDA_RELEASE") || Quickshell.shellPath("..")}/bin/muda`, "app", "root-copy"], "");
    }

    // The program chosen in Settings; if it is not installed, the first of `others` that is
    function role(name: string, args: var): void {
        root.start([`${Quickshell.shellDir}/assets/run-role.sh`, ...(GlobalConfig.general.apps[name] ?? []), "--", ...(root.others[name] ?? []), "--", ...(args ?? [])], "");
    }
}
