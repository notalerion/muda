# Desktop Themes (`themes/`)

Reversible per-profile GTK, Qt (`qtengine` + Kvantum + `kdeglobals`), icon,
cursor, and font selection for `muda`, using only installed or free/open-source
themes (no proprietary Windows fonts, icons, or cursors).

## Profiles (`themes/profiles/*.json`)

`default` is the shell's own look: `apply default` takes back what a profile set
and gives Qt and KDE programs the colours the shell shows now
(`$XDG_STATE_HOME/caelestia/scheme.json` through `profiles/default.colors`,
Caelestia's own template); without such colours it is a `reset`. The shell runs it
at each change of them. In every style links, visited links and grey text are moved
to a contrast of 4.5 on their grounds, in a copy of the Kvantum theme too. Each non-default profile defines `dark` and `light` modes with ordered
preference lists; only themes actually installed on the machine are applied
(otherwise the user's setting is left untouched with a warning). A new style is one more
file there.

`apply.py` chooses and says what goes into which file, `colours.py` reckons the colours,
`ini.py` reads and changes INI files, `give_back.py` writes and gives back. `flatpak.py` lets
programs in Flatpak read the look, and only that; its note is `$XDG_STATE_HOME/muda/flatpak-look.json`.

## Usage

```sh
# Inspect available profiles and what resolves on this machine
python3 themes/apply.py list

# Apply a profile (locked, write-ahead key-level backup)
python3 themes/apply.py apply windows --mode dark
python3 themes/apply.py apply windows-custom --mode light --fallback windows

# Check current state
python3 themes/apply.py status

# The shell's own look, with its colours in Qt programs
python3 themes/apply.py apply default

# Take everything back
python3 themes/apply.py reset
```

For isolated testing without touching `~/.config` or the live session:

```sh
python3 themes/apply.py apply windows --config-dir /tmp/cfg --state-dir /tmp/state --no-live
python3 themes/apply.py reset --config-dir /tmp/cfg --state-dir /tmp/state --no-live
```

## Safety & Reversibility

- **Locking & write-ahead backup**: Holds an exclusive lock
  (`$XDG_STATE_HOME/muda/theme.lock`) for the entire `apply`/`reset`, and
  persists `$XDG_STATE_HOME/muda/theme-backup.json` **before** modifying any
  config file or `gsettings` key so a crash or `SIGKILL` mid-apply never loses
  the user's prior values.
- **Key-level undo & user edit preservation**: Only single keys are ours, in INI and
  JSON files and in `gsettings`; the rest of a file stays byte for byte (line ends, order,
  comments, letters that are not UTF-8; a JSON file is laid out anew). A key that the user
  changed meanwhile is theirs: `reset` leaves it, the next `apply` takes it as what was
  there before. What cannot be given back now (a link, no session bus) stays in the backup.
- **GTK 3 & GTK 4 CSS without symlinks**: Writes a small managed empty file to
  `gtk-3.0/gtk.css` (preventing stale Caelestia `@define-color` rules from
  tinting the profile's GTK 3 theme) and a real `@import url("file://...")`
  file to `gtk-4.0/gtk.css` (and `gtk-dark.css` if present) without symlinks
  into `/usr/share/themes`.
- **Two-writer coordination**: While a non-default profile is active,
  `apply.py` sets `theme.targets.gtk = false` and `theme.targets.qt = false` in
  `caelestia/config.json` so `caelestia-lib` does not overwrite the profile's
  GTK/Qt theme on wallpaper/scheme changes. On `reset`, those keys are restored
  and the shell re-applies its active scheme so restored `gtk.css` matches the
  current scheme.
- **Symlink guard**: If a target file or any parent directory inside
  `config_dir` (such as `~/.config/gtk-3.0` pointing into a dotfiles repo) is a
  symlink, `apply.py` warns and skips it instead of modifying the symlink
  target.

## Tests

```sh
python3 -m unittest discover -s themes/tests
```
