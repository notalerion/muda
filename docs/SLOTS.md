# Slot & Profile Contract

A slot is a folder under `slots/<slot>/`. Adding a slot or implementation adds files only; `ProfileManager.qml` knows no slot names and needs no edits.

## Part contract (`slots/<slot>/<impl>/Surface.qml`)

**Inputs** passed by `ProfileManager`:
- `screen` (`ShellScreen`, `null` for global/engine-hosted slots)
- `tokens` (merged profile + slot tokens, including `mode`: `"dark"` | `"light"`)
- `services` (single facade: `profile`, `clock`, `wm`, `apps`, `session`, `audio`, `brightness`, `network`, `bluetooth`, `power`, `notifications`, `media`, `system`, `tray`, `polkit`, `wallpaper`, `i18n`, plus optional `capture`, `weather`, `files`)
- `bus` (shared event channel: `emit(topic, screenName, payload)`, `open`/`close`/`toggle`/`isOpen`/`closeAll` with per-screen flyout exclusion; safe no-op if nobody listens)
- `committed` (`bool`; map the window only when `true`)

**Outputs** exposed by the part:
- `surfaceReady: true` (must be `true` to pass staging)
- `mustMap: bool` (optional, default `false`; if `true`, a switch waits up to 2 s for `backingWindowVisible` before committing ready)
- `surfaceNamespace`, `reportedExclusiveZone` (optional, reported by `status()`)

**Optional slot metadata** (`slots/<slot>/slot.json`): `scope` (`"perMonitor"` default or `"global"`), `mustMap` (`bool`), `engineHosted` (`bool`).

**Isolation rules** (enforced by `check.sh`):
- Never import another slot, another part, another style, or engine/plugin services.
- Shared visual helpers live in `styles/<style>/`; a part in `slots/<slot>/<style>/` may import only `../../../styles/<style>`.
- **Lock safety**: the engine always owns `WlSessionLock` and PAM (`engineHosted: true`). A `lock` part draws content only (`Item`), uses `services.session.authenticate(pw)` / `busy` / `error` (no `unlock()`), and falls back to built-in content if missing, broken, or via the engine escape key (`Ctrl+Shift+Escape` / `Ctrl+Alt+F12`). `authenticate(pw)` clears `error` and sets `busy` immediately, then sets `busy = false` together with the result so repeated identical errors are distinguishable. `switchTo` is refused while locked.
- **Polkit safety**: the engine loads one `PolkitAgent` only while the active profile provides `polkit` (staying off if another agent is registered). `services.polkit` exposes readonly `active`, `message`, `prompt`, `responseVisible`, `iconName`, `error`, plus `submit(pw)` and `cancel()` (never logs/stores passwords). Parts never register an agent.

## Make a part in five steps

1. Scaffold it: `bash prototype/profiles/new-part.sh <slot> <style>` (creates `slots/<slot>/<style>/Surface.qml`, under 60 lines).
2. Add `slots/<slot>/slot.json` only if the slot is `global`, `mustMap: true`, or `engineHosted: true`.
3. Draw UI using only `tokens` and `services.*`; talk via `bus.toggle(...)`/`bus.emit(...)`. Parts showing uptime or stats call `setUptimeActive`/`setStatsActive(true/false)` while visible. `tray.items[i].item` is the real `SystemTrayItem`. `power` has `plans.ac`/`plans.battery` (seconds, 0 never: `dim screenOff lock sleep hibernate`; actions: `powerButton sleepButton lidClosed`), `setPlan(source, key, value)`, `canSuspend`, `canHibernate`, `hasLid`, `hasProfiles`, `saverBelow`, `keepAwake(minutes)` (0 until switched off, -1 off), `awake`, `awakeUntil`, `awakeReasons` (between `holdReasons(true)` and `(false)` also windows). `capture` offers `screenshot(mode)`, `screenshotArea(x,y,w,h,edit)`, `record(region,sound)`, `recordArea(x,y,w,h,sound)`, `colorPicker()`. `session.openSettings(page)` opens Nexus's default page until S1 adds routing.
4. Put shared helpers in `styles/<style>/`, list each `.qml` in `styles/<style>/qmldir` (`TypeName 1.0 TypeName.qml`, required by `qs:@/qs/...`; multi-file parts also need `qmldir`), and import `../../../styles/<style>`.
5. Run `bash prototype/profiles/check.sh` to verify lint, imports, and profile schemas.

## Make a profile in two steps

1. Create `profiles/<name>.json` with `"extends"` (e.g. `"windows"`) and only your overrides (`mode`, `tokens`, `slots`). Missing slots fall back to `default`. Allowed keys: top-level `name`, `extends`, `mode`, `tokens`, `slots`; per-slot `impl`, `tokens`. Unknown keys fail `check.sh` but are ignored at run time, so a file of a newer release still loads. Inheritance cycles are rejected.
2. Validate with `bash prototype/profiles/check.sh`, then switch live via `qs ipc call profile switchTo <name>` (use `switchTo none` to unload the profile and return to plain Caelestia).

## Your own styles
`~/.config/muda/{profiles,styles,slots}` has the same layout, is never written by an update, and wins over a shipped folder or file of the same name. A profile there may extend the shipped one of its own name. A part there brings its own `styles/<style>`. New files appear in Settings by themselves; a broken one is listed with its error and cannot be chosen; after repairing a part restart the shell. A style that ships needs `profiles/<name>.json` and `styles/<name>/`. Test: `tests/parts/user-styles`.

## Accent colour
`services.accent` holds one accent per style, kept in `STATE/accents.json`: `value`, `shipped`, `changed`, `automatic`, `recent`, `onBars`, `onFrames`; `pick("#rrggbb")`, `setAutomatic(on)` (from the wallpaper), `setOnBars(on)`, `setOnFrames(on)`, `reset()`. The engine puts it over the tokens of the profile (`accent`, `accentBars`, `accentFrames`) and gives the parts on screen new `tokens` at once: use `root.tokens.accent` in bindings, never copy it. A new style only lists its colours as `accentColors` in `styles/<style>/settings/Kit.qml` and shows them on its page. In Caelestia's own look the colour is what its palette is made from. From a terminal: `profile setAccent "#rrggbb"`, `auto` or `""` (shipped).

## Swipes of the touchpad
`tokens.swipes` of a profile gives its set: `{ "3up": "taskview", "3side": "programs", "4side": "desktops", ... }`, names `3` to `5` with `up`, `down`, `side`, values `none`, `desktops`, `programs` (these two sideways) or an `id` of `services.touch.actions`. What is missing stays as Caelestia has it, what the person chose in Settings wins. `services.touch.swipes` is what holds. A part of `taskView` that wants to stay under the fingers hears `taskView.follow` on the bus with `{ at: 0..1 }` and then `{ settle: true }` or a normal close; one that does not listen opens and closes as always.

## Room in the wallpaper
`services.wallpaper.roomsByScreen[screen.name]` is an `Item` in the window of the wallpaper, as large as the bars leave free, under every window and widget. A part that lies on the desktop makes it the `parent` of its content instead of opening a full-screen window (some 30 to 40 MB each). It asks for the keyboard with `property int keyboard` (`WlrKeyboardFocus`) on that content. Without a wallpaper window it is `undefined`: then open a window of your own, as `slots/desktop/windows/Surface.qml` does.

## Desktops
`services.wm.desktopsFor(screen)` gives `[{ id, number, name, screen }]`, in order. Show `name` or `number`, never `id`: ids only go back into `focusWorkspace(id, screen)`, `moveWindowToWorkspace(address, id)`, `closeDesktop(id, screen)`, `renameDesktop(id, name)`, `moveDesktopToScreen(id, screen)`. Also `newDesktop(screen)`, `moveWindowToNewDesktop(address, screen)`, `moveWindowToScreen(address, screen)`, `pinWindow(address)`, `pinProgram(address)`, `isProgramPinned(appId)`, `refresh()` (places of windows, before drawing them small). `desktopWay` is how screens share them: `separate`, `linked`, `shared`, `main`; the engine is `hypr/hyprland/desktops.lua`, the choice `services.multitasking` key `desktops`.
