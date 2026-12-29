# Login Screens (`login/`)

SDDM (Qt 6) greeter themes for `muda`. Because SDDM runs before the user
session and requires root privileges, `muda` **never installs or activates
these automatically** — installation is explicit and reversible.

## Available themes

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
system fonts otherwise. Before copying `login/nothing/` to
`/usr/share/sddm/themes/`, copy the OFL font files from
`prototype/profiles/styles/nothing/fonts/` into
`/usr/share/sddm/themes/muda-nothing/fonts/`.

## Preview without installing (no root)

```sh
sddm-greeter-qt6 --test-mode --theme ./login/nothing
sddm-greeter-qt6 --test-mode --theme ./login/windows
```

## Manual installation (opt-in, requires root)

For Nothing:

```sh
sudo install -d /usr/share/sddm/themes/muda-nothing/fonts
sudo cp login/nothing/Main.qml login/nothing/metadata.desktop login/nothing/theme.conf \
    /usr/share/sddm/themes/muda-nothing/
sudo cp prototype/profiles/styles/nothing/fonts/* \
    /usr/share/sddm/themes/muda-nothing/fonts/
```

For Windows:

```sh
sudo install -d /usr/share/sddm/themes/muda-windows/icons
sudo cp login/windows/Main.qml login/windows/metadata.desktop login/windows/theme.conf \
    /usr/share/sddm/themes/muda-windows/
sudo cp login/windows/icons/* /usr/share/sddm/themes/muda-windows/icons/
```

Enable either theme in `/etc/sddm.conf.d/muda.conf`:

```ini
[Theme]
Current=muda-nothing
# or Current=muda-windows
```

To revert, remove `/etc/sddm.conf.d/muda.conf` and the copied folder under
`/usr/share/sddm/themes/`.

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
