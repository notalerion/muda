#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Opens muda Settings (Nexus) in the active Quickshell instance regardless of
# whether the shell was started from an installed config, MUDA_SHELL, or a sandbox.
set -euo pipefail

try_qs() {
    qs ipc "$@" call nexus open >/dev/null 2>&1
}

# The shell that `muda` started
if pid=$(cat "${XDG_RUNTIME_DIR:-/run/user/$UID}/muda-shell.up" 2>/dev/null) && try_qs --pid "$pid"; then
    exit 0
fi

if [[ -n "${MUDA_SHELL:-}" ]] && try_qs -p "$MUDA_SHELL"; then
    exit 0
fi

if [[ -n "${QS_CONFIG_PATH:-}" ]] && try_qs -p "$QS_CONFIG_PATH"; then
    exit 0
fi

if [[ -n "${QS_CONFIG_NAME:-}" ]] && try_qs -c "$QS_CONFIG_NAME"; then
    exit 0
fi

# Discover running Quickshell instances (handles non-default paths and sandboxes)
if command -v qs >/dev/null 2>&1; then
    while IFS= read -r pid; do
        [[ "$pid" =~ ^[0-9]+$ ]] || continue
        if try_qs --pid "$pid"; then
            exit 0
        fi
    done < <(qs list --all 2>/dev/null | sed -n 's/.*\(PID\|Process ID\):[[:space:]]*\([0-9][0-9]*\).*/\2/p')
fi

if try_qs -c caelestia; then
    exit 0
fi

if command -v caelestia >/dev/null 2>&1 && caelestia shell nexus open >/dev/null 2>&1; then
    exit 0
fi

exec qs ipc call nexus open
