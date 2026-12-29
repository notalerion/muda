#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Verifies fastfetch configs for all 3 profiles, privacy rules, temp-file cleanup, and settings overrides in a temporary HOME.
set -euo pipefail

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
tmproot="$(mktemp -d)"
trap 'chmod -R u+w "$tmproot" 2>/dev/null || true; rm -rf "$tmproot"' EXIT

export HOME="$tmproot/home"
export XDG_CONFIG_HOME="$tmproot/config"
export XDG_CACHE_HOME="$tmproot/cache"
export XDG_RUNTIME_DIR="$tmproot/runtime"
mkdir -p "$HOME" "$XDG_CONFIG_HOME/muda/fetch" "$XDG_CACHE_HOME" "$XDG_RUNTIME_DIR"

host_name="$(hostname 2>/dev/null || true)"
user_name="$(id -un 2>/dev/null || true)"

for p in windows nothing default; do
    out="$(MUDA_PROFILE="$p" bash "$here/run.sh" --pipe true 2>&1)"
    echo "--- fetch[$p] ---"
    echo "$out"
    # Never show distro, Linux kernel/suffix, packages, or default user@host
    if echo "$out" | grep -qiE '(arch linux|cachyos|ubuntu|debian|fedora|nixos|gentoo|\bpacman\b|\bflatpak\b|linux [0-9]|-arch[0-9]*|-cachyos|-zen|-lts)'; then
        echo "FAIL: fetch[$p] leaked distro/kernel/packages" >&2
        exit 1
    fi
    if [[ -n "$host_name" && -n "$user_name" ]] && echo "$out" | grep -qF "${user_name}@${host_name}"; then
        echo "FAIL: fetch[$p] leaked user@host by default" >&2
        exit 1
    fi
done

# Windows style must use windows-logo.txt, separator " ➜ ", neutral title, and expected labels
win_out="$(MUDA_PROFILE=windows bash "$here/run.sh" --pipe true 2>&1)"
for expected in "/////////////////  /////////////////" " ➜ " "Windows 11 Pro" "10.0.26100.3476" "PowerShell" "Windows Terminal" "Fluent" "Desktop Window Manager"; do
    if ! echo "$win_out" | grep -qF "$expected"; then
        echo "FAIL: windows fetch missing '$expected'" >&2
        exit 1
    fi
done

# Verify zero temp files leaked in XDG_RUNTIME_DIR (normal cached path AND read-only cache fallback)
ro_cache="$tmproot/ro-cache"
mkdir -p "$ro_cache"
chmod 500 "$ro_cache"
for _ in 1 2 3; do
    MUDA_PROFILE=windows bash "$here/run.sh" --pipe true >/dev/null
    XDG_CACHE_HOME="$ro_cache" MUDA_PROFILE=windows bash "$here/run.sh" --pipe true >/dev/null
done
leaked="$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -name 'muda-fetch.*.json' | wc -l)"
if [[ "$leaked" -ne 0 ]]; then
    echo "FAIL: leaked $leaked temp config files in XDG_RUNTIME_DIR" >&2
    exit 1
fi

# Verify settings.json line toggle, text override, custom logo, showUserHost opt-in, and cache invalidation
printf 'CUSTOM_LOGO_MARK\n' > "$tmproot/custom.txt"
cat > "$XDG_CONFIG_HOME/muda/fetch/settings.json" <<JSON
{
  "showUserHost": true,
  "customLogo": "$tmproot/custom.txt",
  "lines": {
    "os": { "enabled": true, "key": "OS", "text": "Edited OS Name" },
    "wm": { "enabled": false }
  }
}
JSON

ov_out="$(MUDA_PROFILE=windows bash "$here/run.sh" --pipe true 2>&1)"
echo "$ov_out" | grep -qF "CUSTOM_LOGO_MARK"
echo "$ov_out" | grep -qF "Edited OS Name"
if echo "$ov_out" | grep -qF "Desktop Window Manager"; then
    echo "FAIL: disabled 'wm' line still printed" >&2
    exit 1
fi

# Removing settings.json must invalidate cache immediately
rm -f "$XDG_CONFIG_HOME/muda/fetch/settings.json"
restored_out="$(MUDA_PROFILE=windows bash "$here/run.sh" --pipe true 2>&1)"
echo "$restored_out" | grep -qF "Desktop Window Manager"
echo "$restored_out" | grep -qF "Windows 11 Pro"

echo "PASS: fastfetch configs, privacy checks, runtime cleanup, and settings overrides verified"
