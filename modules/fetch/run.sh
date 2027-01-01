#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Profile-aware fastfetch launcher.
# Never exposes distro, distro logo, kernel suffix, package manager, or user/host
# unless showUserHost is explicitly enabled in settings.json.
set -euo pipefail

if ! command -v fastfetch >/dev/null 2>&1; then
    echo "muda fetch: fastfetch is not installed" >&2
    exit 127
fi

src="${BASH_SOURCE[0]}"
if [[ ! -L $src && $src == /* && $src != */./* && $src != */../* ]]; then
    here="${src%/*}"
else
    here="$(cd -- "$(dirname -- "$src")" && pwd)"
fi
cfg_dir="${MUDA_USER_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/muda}"

worn="${MUDA_PROFILE:-}" extends=""
if [[ -z "$worn" && -r "$cfg_dir/active-profile" ]]; then
    { IFS= read -r worn; IFS= read -r extends; } < "$cfg_dir/active-profile" || true
fi
profile="default"
for style in "$worn" "$extends"; do
    [[ -n $style && -z ${style//[A-Za-z0-9_-]/} && -f "$here/configs/$style.json" ]] || continue
    profile=$style
    break
done

base_cfg="$here/configs/${profile}.json"
settings_file="$cfg_dir/fetch/settings.json"
cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/muda/fetch"
cache_cfg="$cache_dir/${profile}.json"
settings_mark="$cache_dir/.${profile}.has-settings"

# Lines that wrap around the logo are a mess: a small window shows only the text
cols=0
[[ ! -t 1 ]] || read -r _ cols < <(stty size </dev/tty 2>/dev/null) || true
((cols == 0 || cols >= 94)) || set -- --logo none "$@"

# Zero-fork fast path when the cached config is already up to date.
if [[ -r "$cache_cfg" && ! "$base_cfg" -nt "$cache_cfg" && ! "$src" -nt "$cache_cfg" ]]; then
    if [[ -f "$settings_file" ]]; then
        if [[ -e "$settings_mark" && ! "$settings_file" -nt "$cache_cfg" ]]; then
            exec fastfetch --config "$cache_cfg" "$@"
        fi
    elif [[ ! -e "$settings_mark" ]]; then
        exec fastfetch --config "$cache_cfg" "$@"
    fi
fi

tmp_cfg=""
cleanup() {
    if [[ -n "$tmp_cfg" ]]; then
        rm -f "$tmp_cfg"
    fi
}
trap cleanup EXIT

generate_cfg() {
    local out_path="$1"
    python3 -I - "$base_cfg" "$settings_file" "$here" "$here/logos" "$out_path" <<'PY'
import json
import os
import sys

base_path, settings_path, fetch_dir, logo_dir, out_path = sys.argv[1:6]

with open(base_path, "r", encoding="utf-8") as f:
    cfg = json.load(f)

settings = {}
if os.path.isfile(settings_path):
    try:
        with open(settings_path, "r", encoding="utf-8") as f:
            parsed = json.load(f)
            if isinstance(parsed, dict):
                settings = parsed
    except Exception:
        settings = {}

logo = cfg.get("logo")
if isinstance(logo, dict) and isinstance(logo.get("source"), str):
    logo["source"] = (
        logo["source"]
        .replace("__FETCH_DIR__", fetch_dir)
        .replace("__LOGO_DIR__", logo_dir)
    )

custom_logo = settings.get("customLogo")
if isinstance(custom_logo, str) and custom_logo.strip():
    expanded = os.path.expanduser(custom_logo.strip())
    if os.path.isfile(expanded):
        cfg["logo"] = {
            "type": "file-raw",
            "source": expanded,
            "padding": {"top": 1, "left": 2},
        }

line_overrides = settings.get("lines")
if not isinstance(line_overrides, dict):
    line_overrides = {}

show_user_host = settings.get("showUserHost") is True
has_title_slot = any(isinstance(m, dict) and m.get("id") == "title" for m in cfg.get("modules", []))

out_modules = []
if show_user_host and not has_title_slot:
    out_modules.append({"type": "title"})
    out_modules.append("separator")

for mod in cfg.get("modules", []):
    if isinstance(mod, str):
        out_modules.append(mod)
        continue
    if not isinstance(mod, dict):
        continue
    mod = dict(mod)
    mod_id = str(mod.pop("id", ""))
    ov = line_overrides.get(mod_id) if mod_id else None
    if mod_id == "title" and show_user_host and not (isinstance(ov, dict) and isinstance(ov.get("text"), str)):
        mod = {"type": "title"}
    if isinstance(ov, dict):
        if ov.get("enabled") is False:
            continue
        if isinstance(ov.get("key"), str):
            mod["key"] = ov["key"]
        if isinstance(ov.get("text"), str) and mod.get("type") == "custom":
            mod["format"] = ov["text"]
    out_modules.append(mod)

cfg["modules"] = out_modules

with open(out_path, "w", encoding="utf-8") as f:
    json.dump(cfg, f)
PY
}

if { [[ -d "$cache_dir" ]] || mkdir -p "$cache_dir" 2>/dev/null; } && [[ -w "$cache_dir" ]]; then
    tmp_cfg="$(mktemp "$cache_dir/.${profile}.XXXXXX.json")"
    generate_cfg "$tmp_cfg"
    mv -f "$tmp_cfg" "$cache_cfg"
    tmp_cfg=""
    if [[ -f "$settings_file" ]]; then
        : > "$settings_mark"
    else
        rm -f "$settings_mark"
    fi
    trap - EXIT
    exec fastfetch --config "$cache_cfg" "$@"
else
    runtime_base="${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}"
    tmp_cfg="$(mktemp "$runtime_base/muda-fetch.XXXXXX.json")"
    generate_cfg "$tmp_cfg"
    fastfetch --config "$tmp_cfg" "$@"
fi
