#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Applies a muda profile colour theme to kitty without overwriting user.conf.
# Copies themes into user config so no release path is referenced, then reloads
# open kitty windows in the current session.
# Usage: apply-profile.sh <default|nothing|windows> [dark|light]
set -euo pipefail

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
profile="${1:-default}"
mode="${2:-dark}"

case "$profile" in
    default|nothing|windows) ;;
    *) profile="default" ;;
esac

theme_file="${profile}.conf"
if [[ "$mode" == "light" && -f "$here/kitty/themes/${profile}-light.conf" ]]; then
    theme_file="${profile}-light.conf"
fi

cfg_base="${MUDA_USER_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/muda}"
cfg_root="$cfg_base/terminal"
mkdir -p "$cfg_root/themes"

for tf in "$here"/kitty/themes/*.conf; do
    [[ -f "$tf" ]] || continue
    cp -f "$tf" "$cfg_root/themes/$(basename "$tf")"
done

# Relative symlink inside user config dir: zero release paths, survives module deletion.
ln -sfn "themes/${theme_file}" "$cfg_root/current-theme.conf"

# Reload open kitty windows in the current session (socket if enabled + session-scoped SIGUSR1).
python3 "$here/hook.py" reload "$cfg_root/current-theme.conf"
