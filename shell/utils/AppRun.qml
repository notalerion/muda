pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import Caelestia.Config
import Caelestia.I18n

// Starts the user's programs. They get the environment of the session, not ours.
Singleton {
    id: root

    // {"NAME": "value" or null (unset)}: set by whoever starts the shell with folders of its own
    readonly property var environment: {
        // `muda` sets this one for the shell only
        const own = { MALLOC_CONF: null, LP_NUM_THREADS: null, OMP_NUM_THREADS: null, QT_FFMPEG_DECODING_HW_DEVICE_TYPES: null, SHLVL: null, MUDA_FETCH_SHOWN: null };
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

    // A group of its own: it lives on when the shell ends, and does not count as its memory
    function apart(command: var): var {
        return [`${Quickshell.shellDir}/assets/run-app.sh`, ...command];
    }

    function start(command: var, directory: var): void {
        const context = {
            command: root.apart(command),
            environment: root.environment
        };
        if (directory)
            context.workingDirectory = String(directory);
        Quickshell.execDetached(context);
    }

    function inTerminal(command: var, directory: var): void {
        const script = 'cd -- "$1" 2>/dev/null; closes=$2; shift 2; "$@"; printf "\\n%s " "$closes"; read -r _';
        root.role("terminal", ["-e", "sh", "-c", script, "muda", String(directory || Quickshell.env("HOME")), Tr.tr("Enter closes this window."), ...command]);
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
