#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Verifies kitty config parsing and profile theme application using a temporary HOME.
set -euo pipefail

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
tmproot="$(mktemp -d)"
trap 'rm -rf "$tmproot"' EXIT

export HOME="$tmproot/home"
export XDG_CONFIG_HOME="$tmproot/config"
export XDG_CACHE_HOME="$tmproot/cache"
export XDG_STATE_HOME="$tmproot/state"
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$XDG_STATE_HOME"

apply() {
    printf '{"consentGranted": true, "profile": "%s", "mode": "%s"}' "$1" "$2" | python3 "$here/hook.py" apply
    readlink "$XDG_CONFIG_HOME/muda/terminal/current-theme.conf"
}
for p in default nothing windows; do
    [[ "$(apply "$p" dark)" == "themes/$p.conf" ]]
done
[[ "$(apply windows light)" == themes/windows-light.conf ]]

if command -v kitty >/dev/null 2>&1; then
    kitty +runpy "
from kitty.config import load_config
bad = []
o = load_config('$here/kitty/kitty.conf', accumulate_bad_lines=bad)
assert not bad, f'kitty config errors: {bad}'
assert o.font_size == 12.0, f'font_size={o.font_size}'
assert o.scrollback_lines == 20000, f'scrollback_lines={o.scrollback_lines}'
assert o.allow_remote_control == 'no', f'allow_remote_control={o.allow_remote_control}'
assert o.enable_audio_bell is False, f'enable_audio_bell={o.enable_audio_bell}'
assert o.tab_bar_style == 'powerline', f'tab_bar_style={o.tab_bar_style}'
assert o.tab_powerline_style == 'slanted', f'tab_powerline_style={o.tab_powerline_style}'
assert o.cursor_trail == 1, f'cursor_trail={o.cursor_trail}'
assert list(o.enabled_layouts) == ['splits', 'stack'], f'enabled_layouts={o.enabled_layouts}'
km = o.keyboard_modes[''].keymap
defs = [d.human_repr() for defs_list in km.values() for d in defs_list]
assert any('MUDA_NO_AUTO_FETCH=1' in d and '--type=tab' in d for d in defs), 'new tab must set MUDA_NO_AUTO_FETCH=1'
assert any('MUDA_NO_AUTO_FETCH=1' in d and '--location=split' in d for d in defs), 'split must set MUDA_NO_AUTO_FETCH=1'
assert not any(d == 'new_window' for d in defs), f'default kitty split shortcut should be cleared: {defs}'
print('kitty.conf parsed cleanly:', o.font_size, o.scrollback_lines, o.tab_bar_style, o.tab_powerline_style, f'mappings={len(defs)}')
"
    echo "PASS: kitty.conf parsed with 0 bad lines, themes linked"
else
    echo "PASS: themes linked (kitty binary not installed)"
fi
