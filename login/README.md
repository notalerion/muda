# Login Screens (`login/`)

SDDM (Qt 6) greeter themes for `muda`. Because SDDM runs before the user
session and requires root privileges, `muda` **never installs or activates
these automatically** — installation is explicit and reversible.

## Installing

`login/install [muda|windows|nothing|default]` asks, then changes the sign-in screen of this computer; `login/install off`
goes back. `login/install --system` is for `os/iso/setup` only and asks nothing;
`login/install --refresh` is for `muda-update` and renews the theme `muda` only where it is the chosen one.

What the themes share is `login/common/Login.qml`; each theme has a link to it. Copy a theme with `cp -rL`.

## Available themes

`login/muda/Main.qml` chooses: `Plain.qml` after the start of the computer, after signing out the look of the style that
was on. The session leaves an empty folder `UID.LOOK` in `/run/muda-login`; only names in the fixed list count. A look
that does not load, or Ctrl+Shift+Escape, brings `Plain.qml`. Each of the others can also be installed alone.

- **`login/muda/` (`muda`)**: the default of the installed system, in the look of the start menu (`os/grub`) and of
  the disk password (`os/plymouth/muda`), with the same pictures at the same place. They are made by `os/grub/make.py`.
- **`login/default/` (`muda-default`)**: the lock of Caelestia: clock in two colours, picture in the clam shell, pill.
- **`login/nothing/` (`muda-nothing`)**: Monochrome Nothing/Glyph login screen
  with a semicircular camera-dial session wheel, 32-glyph tachometer password
  feedback, keyboard-navigable power ring, responsive landscape and rotated
  portrait layouts, and a minute-aligned idle clock (`showSeconds=false` by
  default). Adapted from `upstream/glyph-rice/config/sddm/glyph` (GPL-3.0).
- **`login/windows/` (`muda-windows`)**: Brand-free Windows 11 style login
  screen using free fonts (`Selawik` / `Inter`), pure QML avatar geometry,
  MIT-licensed Fluent System Icons (`login/windows/icons/`), optional curtain
  view, minute-aligned idle clock, session/keyboard/power flyouts, and
  responsive landscape + portrait layout. No proprietary Windows fonts, icons,
  or wallpapers are shipped.

## Fonts (`muda-nothing`)

`login/nothing/Main.qml` loads the bundled SIL OFL 1.1 Glyph fonts (`Doto`,
`Space Grotesk`, `Space Mono`) from `fonts/` when present, and falls back to
system fonts otherwise. `login/nothing/fonts` is a link to those of the style.

## Preview without installing (no root)

```sh
sddm-greeter-qt6 --test-mode --theme ./login/muda
sddm-greeter-qt6 --test-mode --theme ./login/nothing
sddm-greeter-qt6 --test-mode --theme ./login/windows
sddm-greeter-qt6 --test-mode --theme ./login/default
```

## Theme options (`theme.conf`)

### `login/nothing/theme.conf`
| Key | Default | Description |
|---|---|---|
| `clock24` | `true` | 24-hour (`true`) or 12-hour (`false`) clock |
| `grid` | `true` | Subtle 32 px dot-grid background |
| `light` | `false` | Light (`#e9e9e9`) vs dark (`#000000`) monochrome palette |
| `showSeconds` | `false` | Tick every second (`true`) or once per minute (`false`) |
| `animateStartup` | `true` | Run the one-shot power-on sweep at greeter launch |

### `login/windows/theme.conf`
| Key | Default | Description |
|---|---|---|
| `clock24` | `true` | 24-hour (`true`) or 12-hour (`false`) clock |
| `startOnCurtain` | `false` | Show lock-style curtain first (`true`) or go straight to sign-in (`false`) |
| `fontFamily` | `Selawik` | UI font family (free SIL OFL fallback: `Inter`, `Noto Sans`) |
| `accent` | `#4cc2ff` | Focus indicator and progress bar accent color |
| `background` | *(empty)* | Optional path to a custom background image (matches Windows lock screen) |
| `avatar` | *(empty)* | Optional path to a user avatar image on single-user systems (falls back to SDDM user icon / silhouette) |
| `displayName` | *(empty)* | Optional display name override on single-user systems (falls back to SDDM user real name / login name) |
| `locale` | *(empty)* | Optional locale (e.g. `en_US`, `es_ES`) matching the desktop lock screen |
