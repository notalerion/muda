# Slot & Profile Contract

The contract, for whoever draws a part. Step by step, with examples that run: [CREATE-A-STYLE.md](CREATE-A-STYLE.md).

A slot is a folder under `slots/<slot>/`. Adding a slot or implementation adds files only; `ProfileManager.qml` knows no slot names and needs no edits.

## The slots
`bar` `launcher` `quickSettings` `notifications` `osd` `lock` `power` `taskView` `altTab` `snap` `polkit` `ask` `screenshot` `recorder` `widgets` `wallpaper` `desktop` `deck` `clipboard` `run` `emoji` `layouts` `shortcuts` `magnifier` `project` `share` `cast`. `snap` and `run` are drawn only by `windows`, `deck` only by `nothing`.

## Part contract (`slots/<slot>/<impl>/Surface.qml`)

**Inputs** passed by `ProfileManager`:
- `screen` (`ShellScreen`, `null` for global/engine-hosted slots)
- `tokens` (merged profile + slot tokens, including `mode`: `"dark"` | `"light"`)
- `services` (single facade; every service is a line in `shell/profiles/Services.qml`, which is the list that holds: a file in `shell/profiles/services/`, or one of `shell/services/` as it is. Which part uses which: [LAYERS.md](LAYERS.md#services-of-each-part))
- `bus` (shared event channel: `emit(topic, screenName, payload)`, `open`/`close`/`toggle`/`isOpen`/`closeAll` with per-screen flyout exclusion; safe no-op if nobody listens)
- `committed` (`bool`; map the window only when `true`)

**Outputs** exposed by the part:
- `surfaceReady: true` (must be `true` to pass staging)
- `mustMap: bool` (optional, default `false`; if `true`, a switch waits up to 2 s for `backingWindowVisible` before committing ready)
- `surfaceNamespace`, `reportedExclusiveZone` (optional, reported by `status()`)

**Optional slot metadata** (`slots/<slot>/slot.json`): `scope` (`"perMonitor"` default or `"global"`), `mustMap` (`bool`), `engineHosted` (`bool`), `whenOpened` (`bool`: a part of ours is read and built when `bus` first opens it, not with the style; only for one that does nothing until then, and a `PanelSurface`, which asks `bus.isOpen` when it is made).

**Isolation rules** (enforced by `check.sh`):
- Never import another slot, another part, another style, or engine/plugin services. `qs.pieces` and `qs.pieces.desktop` are for every style ([Shared pieces](#shared-pieces)). Which modules of Qt and Quickshell are free, with the reason, is `ALLOWED_MODULES` in `check.sh`.
- Shared visual helpers live in `styles/<style>/`; a part in `slots/<slot>/<style>/` may import only `../../../styles/<style>`.
- **Lock safety**: the engine always owns `WlSessionLock` and PAM (`engineHosted: true`). A `lock` part draws content only (`Item`), uses `services.session.authenticate(pw)` / `busy` / `error` (no `unlock()`), and falls back to built-in content if missing, broken, or via the engine escape key (`Ctrl+Shift+Escape` / `Ctrl+Alt+F12`). `authenticate(pw)` clears `error` and sets `busy` immediately, then sets `busy = false` together with the result so repeated identical errors are distinguishable. `switchTo` is refused while locked.
- **Polkit safety**: the engine loads one `PolkitAgent` only while the active profile provides `polkit` (staying off if another agent is registered). `services.polkit` exposes readonly `active`, `message`, `prompt`, `responseVisible`, `iconName`, `error`, plus `submit(pw)` and `cancel()` (never logs/stores passwords). Parts never register an agent.

## Make a part in five steps

1. Scaffold it: `bash prototype/profiles/new-part.sh <slot> <style>` (creates `slots/<slot>/<style>/Surface.qml`, under 60 lines).
2. Add `slots/<slot>/slot.json` only if the slot is `global`, `mustMap: true`, or `engineHosted: true`.
3. Draw UI using only `tokens` and `services.*`; talk via `bus.toggle(...)`/`bus.emit(...)`. Parts showing uptime or stats call `setUptimeActive`/`setStatsActive(true/false)` while visible. `tray.items[i].item` is the real `SystemTrayItem`. `power` has `plans.ac`/`plans.battery` (seconds, 0 never: `dim screenOff lock sleep hibernate`; actions: `powerButton sleepButton lidClosed`), `setPlan(source, key, value)`, `canSuspend`, `canHibernate`, `hasLid`, `hasProfiles`, `saverBelow`, `keepAwake(minutes)` (0 until switched off, -1 off), `awake`, `awakeUntil`, `awakeReasons` (between `holdReasons(true)` and `(false)` also windows). `capture` offers `screenshot(mode)`, `screenshotArea(x,y,w,h,edit,points,stills)`, `copyTextArea(x,y,w,h,stills)`, `wait(seconds, screenName)` (one of `secondsToWait`; the screens are frozen after it and the slot `screenshot` opens: draw them with `ScreenStill`, the count with `CaptureCount` of `qs.pieces`, and call `takeStills()` for `stills` before the panel closes), `record(region,sound)`, `recordArea(x,y,w,h,sound)`, `colorPicker()`. `clock.time(date)`, `clock.timeWithSeconds(date)` and `clock.hour(date)` say any time as the person chose it (`clock.twelve`); never by the region. `session.openSettings(page)` opens Settings at that page, by its name (`"display"`, `"sound"`, `"updates"`; more in `shell/profiles/services/pages.qml`); a name nobody has opens the first page.
4. Put shared helpers in `styles/<style>/`, list each `.qml` in `styles/<style>/qmldir` (`TypeName 1.0 TypeName.qml`, required by `qs:@/qs/...`; multi-file parts also need `qmldir`), and import `../../../styles/<style>`.
5. Run `bash prototype/profiles/check.sh` to verify imports, `qmldir`, and profile schemas; `tools/qml-check` says what does not load.

## The profile file
How to write one and switch to it: [CREATE-A-STYLE.md](CREATE-A-STYLE.md#a-style-in-ten-minutes). What holds:
- Allowed keys: top-level `name`, `extends`, `mode`, `tokens`, `look`, `slots`; per-slot `impl`, `tokens`. Unknown keys fail `check.sh` but are ignored at run time, so a file of a newer release still loads. Inheritance cycles are rejected.
- Missing slots come from the profile in `extends`, then from `default`. `look` is for the programs of Muda: [THEMES.md](THEMES.md#the-look-of-programs-the-key-look).
- `switchTo default` and `switchTo none` do the same: no profile is loaded, plain Caelestia is there. The file `default.json` only fills the gaps of the others.

Tokens that the engine itself reads, beside those the parts read:

|Token|What|
|-|-|
|`accent`|the accent as shipped; what the user chose goes over it (below)|
|`sounds`|list of sound sets, the first that has the sound: [Sounds](CREATE-A-STYLE.md#sounds)|
|`pointer`|list of pointers, the first that is there: [Pointer](CREATE-A-STYLE.md#pointer)|
|`swipes`|swipes of the touchpad (below)|
|`holdWindows`|`false`: a dragged window does not stick at the edge between two screens until the user wants it; `displays.hold_unless_chosen` in the Hyprland profile says the same|
|`startOverFullscreen`|`true`: the key of Start opens it over a full-screen window too, such as a film; in a game a tap on Super stays quiet as long as the user has it so (Settings, Games)|
|`taskbar`|options of the taskbar the style begins with, keys as in `shell/profiles/services/taskbar.qml`|
|`greyShell`|`true`: what Caelestia draws itself (menus, Settings without a kit) has its colours without hue|
|`lights`|colours of keyboard lights "in the colours of the style": a list of colours, or `"accent"`: the accent, lighter and darker. Without it Caelestia's palette|
|`desktop`|`{ "showIcons": false }`: no icons on the desktop until the user wants them|
|`desktopWidgets`, `firstWidgets`|the set of desktop widgets the style begins with; `firstWidgets` only for somebody new to Muda|

## Your own styles
`~/.config/muda/{profiles,styles,slots}` has the same layout, is never written by an update, and wins over a shipped folder or file of the same name. A profile there may extend the shipped one of its own name. A part there brings its own `styles/<style>`. New files appear in Settings by themselves; a broken one is listed with its error and cannot be chosen; after repairing a part restart the shell. A style that ships needs `profiles/<name>.json` and `styles/<name>/`. Test: `tests/parts/user-styles`.

## Accent colour
`services.accent` holds one accent per style, kept in `STATE/accents.json`: `value`, `shipped`, `changed`, `automatic`, `recent`, `onBars`, `onFrames`; `pick("#rrggbb")`, `setAutomatic(on)` (from the wallpaper), `setOnBars(on)`, `setOnFrames(on)`, `reset()`. The engine puts it over the tokens of the profile (`accent`, `accentBars`, `accentFrames`) and gives the parts on screen new `tokens` at once: use `root.tokens.accent` in bindings, never copy it. A new style only lists its colours as `accentColors` in `styles/<style>/settings/Kit.qml` and shows them on its page. In Caelestia's own look the colour is what its palette is made from. From a terminal: `profile setAccent "#rrggbb"`, `auto` or `""` (shipped).

## High contrast
One switch, `services.access.highContrast`, that lies over the tokens of every style: `contrast: true`, `transparency: false`, no tint, and `bg`, `surface`, `raised`, `border`, `quiet`, `muted`, `fg` in black and white (`shell/services/HighContrast.qml`). A part that takes its colours from these tokens follows by itself; one with greys or see-through grounds of its own asks `tokens.contrast`.

## Swipes of the touchpad
`tokens.swipes` of a profile gives its set: `{ "3up": "taskview", "3side": "programs", "4side": "desktops", ... }`, names `3` to `5` with `up`, `down`, `side`, values `none`, `desktops`, `programs` (these two sideways) or an `id` of `services.touch.actions`. What is missing stays as Caelestia has it, what the person chose in Settings wins. `services.touch.swipes` is what holds. A part of `taskView` that wants to stay under the fingers hears `taskView.follow` on the bus with `{ at: 0..1 }` and then `{ settle: true }` or a normal close; one that does not listen opens and closes as always.

## Room in the wallpaper
`services.wallpaper.roomsByScreen[screen.name]` is an `Item` in the window of the wallpaper, as large as the bars leave free, under every window and widget. A part that lies on the desktop makes it the `parent` of its content instead of opening a full-screen window (some 30 to 40 MB each). It asks for the keyboard with `property int keyboard` (`WlrKeyboardFocus`) on that content. Without a wallpaper window it is `undefined`: then open a window of your own, as `shell/pieces/desktop/DesktopIcons.qml` does.

## Shared pieces
`shell/pieces` holds what is the same in every style and has no look. A part, also one of your own in `~/.config/muda`, takes it with `import qs.pieces`.
- `PanelWay`: the way of a panel in and out. The style gives `enterTime`, `exitTime`, `fadeTime`, `enterCurve`, `exitCurve`, `fadeOnly`; read `progress`, `fade`, `running`; call `open()`, `close()`, `follow(at)`, `settle()`, `reset()`; it answers `closed()`. In `windows` and `nothing` it is `PanelMotion` with their times.
- `PanelSurface`: a panel without a look. It opens and closes with the bus, holds the keyboard, closes at Escape and at a click beside it, gives the keyboard to a window that opens, and lets its picture go. The style gives `slot`, `style` and `view`, a `PanelView` with its `motion`; the rest has a usual value: `edges`, `overBar`, `covers`, `passive`, `keyboard`, `keep`, `fresh`, `hitArea`. In `windows` it is `WPanel`, in `nothing` `GlyphPanel`; for a panel behind a key `WKeyPanel` and `KeyPanel`. Shortest example: `slots/run/windows/Surface.qml`.
- `AtOnce`: the `motion` of a panel that stands and goes without a way.
- `Reads`: a service that works only while somebody shows it is told so: `Reads { of: root.services.cast }` in what shows it, `when` if that can be hidden and stay, `by` where its function is not called `hold` (`"watch"`, `"setStatsActive"`). In a `QtObject`, which takes no child: `readonly property Reads reads: Reads { ... }`. Never the pair of `hold(true)` and `hold(false)` by hand.
- `PanelKeeper`: when a panel is built and let go. `PanelSurface` has it inside.
- `Tint`: `tinted(grey, accent, amount)`, `glass(grey, behind)`, `textOn(colour)`.
- `OverviewContent`: the whole `taskView` without a look; the style gives sizes and `motion`, draws `arrangedToplevels` and `desktops`. `OverviewDesktop`: one of its desktops, what it is, `close()`, `rename()`. `OverviewWindow`: a window, `close()`, `pin()`, `pinProgram()`, `minimizeOrRestore()`. `NameEdit`: a name written anew in its place. `WindowPicture`: what a window shows. `WindowOnDesktop`: the same, small, at its place in `stage`. `CarryHandler`: drag, answers `dropped(at)`.
- `SwitcherSurface`, `SwitcherWindow`, `SwitcherContent`, `SwitcherCard`: the whole `altTab` without a look. Shortest example: `slots/altTab/nothing`.
- `ValueShown`: when and what an `osd` shows: `standing`, `shown`, `kind`, `value`, `muted`. `PowerContent`: a `PanelView` for `power` with `choices` from `services.session.offers([names])` (after `reboot` comes `rebootInto` for each other system of this computer, from `session.otherSystems`; `findOtherSystems(words)` is for a search), `index`, `take(choice)`.
- For a bar: `services.taskbar.titleOn(screen)` (program and title of the window in use), `services.wm.stepDesktop(screen, by, round)`, `fullscreenOn(screen)`, `services.network.name`, `services.power.leftText`. For what is shown of the weather and the load: `services.weather.daylight(date)`, `rises` and `sets` (minutes of the day), `degrees(text)`; `services.system.speed(bytes)`, `traffic(count)` with the signal `trafficMeasured`. `Played`: how far the song is.
- `LockPart`: the whole `lock` without a look: who has the keys, `busy`, `error`, `timeOf(date)`, `locale`, `weather`, `song`, `reserve`, `onMain`, `sendIn(password)`; the style gives `view`, an `Item` with `takeFocus()` and `hasKeys`.
- `AskPart` (`qs.pieces.desktop`): the whole `ask`, questions of programs outside; the style gives `skin`, the same `DesktopSkin` as its desktop.
- `PasswordSurface`, `PasswordContent`: the whole `polkit` without a look; the style gives `field`, a `TextInput`.
- `ClipboardChoice`: the clipboard history without a look. Give it `past` (`services.clipboard`), `open` and your `list`; the list takes its `model`, the keys go to `press(event)`. Read `at`, `current`, `clearable`, `lacking` (`""`, `programs`, `off`, `failed`, `unmatched`, `reading`, `empty`); call `start()` when it opens, `paste(entry)`, `pin(entry)`, `remove(entry)`; close at `done()`.
- `EmojiChoice`: the same for `emoji`, with `source` (`services.emoji`), `field` and `list`. Read `tab`, `tabs`, `lines`, `columns`, `faces`, `chosen`, `unmatched`, `isAt(line, at)`; call `show(tab)`, `press(event)`; close at `done()`.
- `ShortcutChoice`: the same for `shortcuts`, with `source` (`services.shortcuts`), `open`, `tr` and `typed`. The list takes its `model`: lines of `{ id, heading, text, more, keys, note, asks, changed }`; call `choose(id)`, `press(event)`; read `waiting`.
- `import qs.pieces.desktop`: `DesktopIcons` is the whole part `desktop`: places, selection, renaming, drag, menu, questions. A style only fills its `skin: DesktopSkin { font; fg; accent; pane; border; ... }`; what it leaves out follows from those. Shortest example: `slots/desktop/default/Surface.qml`.
`services.notifications`: `list` and `popups` (what has just arrived; empty while locked or muted; a part draws `popupsOn(screenName)`, those for its screen: beside a full screen they go to one that is free) of `{ id, summary, words, rich, appName, appIcon, image, urgency, timeStr, actions, buttons, opens }`, `groups` of `{ appName, appIcon, notifications }`. What a program wrote is drawn as `words` (plain text) or `rich` (only b, i, u, line ends and web links, for `Text.StyledText`); never draw `body`. `buttons` are the actions without `default`; `opens`: there is one, `invokeAction(id, "default")`. `services.apps.sender(appName, appIcon)` gives the name and icon to show.
`services.notifications.openLink(link)` opens a web or mail address and says whether it did; `services.notifications.copiesOf(note)` gives what can be copied of a notice, `[{ what, text }]`, and `copy(note, what)` does it, a code as a password; `services.wm.minimizeWindow("")` and `toggleMaximizeWindow("")` take the window in use.

`services.taskbar`: `buttonsOn(screenName, main)` gives the buttons of the programs, pinned ones too, `windowButtonsOn(screenName, buttons)` one for each window, `programsOn(screenName)` only what runs there: `{ key, appId, name, icon, label, pinned, windows, active, minimized }`. `pressButton(button, another)` (false: several windows, let one choose), `middlePress`, `closeButton`, `unreadOf(button)` (what the program says itself, else its notices; 0 while quiet), `howFar(button)` (0 to 1 of a copy, a download, an export; -1: nothing), `hasFailed(button)`, `soundOf(button)` (`on`, `muted`, or empty: plays nothing, or not sure) with `toggleSound(button)`, `recentOf`, `orderButtons(groups)` after dragging. `waitsFor(button)`: one of its windows came while one typed in another and got no keys.

## Desktops
`services.wm.desktopsFor(screen)` gives `[{ id, number, name, screen }]`, in order. Show `name` or `number`, never `id`: ids only go back into `focusWorkspace(id, screen)`, `moveWindowToWorkspace(address, id)`, `closeDesktop(id, screen)`, `renameDesktop(id, name)`, `moveDesktopToScreen(id, screen)`. Also `newDesktop(screen)`, `moveWindowToNewDesktop(address, screen)`, `moveWindowToScreen(address, screen)`, `pinWindow(address)`, `pinProgram(address)`, `isProgramPinned(appId)`, `refresh()` (places of windows, before drawing them small). `services.elsewhere` is for the windows of the other screens: `windowsBeside(screenName)` (`[{ address, title }]`), `bring(address, screenName)`, `press(screenName)` for all of them, or back while `fetched`. `desktopWay` is how screens share them: `separate`, `linked`, `shared`, `main`; the engine is `hypr/hyprland/desktops.lua`, the choice `services.multitasking` key `desktops`.

## Alt+Tab and task view
The engine holds the behaviour, a part draws it. `services.switcher`: `begin(screenName, direction, altHeld)` when the list opens, `end(screenName)` when it is gone; `windows` in order of use, `index`, `rows({ spacing, room, header, preview, minWidth, maxWidth })`, `sizeOf(rows, spacing)`, `isChosen(address, index)`, `press(key, modifiers, repeated, rows)`, `release(key, repeated)`, `hover(index)`, `pointerAt(x, y)`, `pick`, `closeWindow`, `step`, `commit`; it answers with `picked(address, minimized)`, `dismissed()` and `stepped()` (bring the chosen row into view). `services.overview`: `desktops(screenName)`, `windows(screenName)`, `windowsOn(desktopId)`, `rows(windows, widthOf, spacing, room)`, `scaled(window, largest, smallest)`, `isShown(desktop)`, `isLast(desktop, among)`, `dropWindow(window, screenName, at, onto)`, `dropDesktop(desktop, screenName, at, onto)`, `enterDesktop(desktop, screenName)`, `manyScreens`, `allScreens`, `showScreens("current" or "all")`.

## New programs
A program installed in the last week and not opened yet: `services.apps.isNew(id)`, and `services.apps.newest`, the newest first.

## Choosing a wallpaper
`services.wallpaper.choice.createObject(owner)` gives one open list, one for each screen: `begin(screenName)` when it opens, `end()` when it is gone (what was only tried on comes back).
- Read: `entries`, `groups`, `current`, `index`, `live` (the path on this screen), `hasOwn`, `upright`, `rows(columns)`: `[{ id, items }]`, each with `flatIdx`.
- Write: `query`, `group`, `shape` (`portrait`, `landscape`, `""` for all), `onlyHere`.
- Call: `click(index)`, `choose(index)`, `random()`, `take()`, `back()`, `adjust()`, `dropOwn()`, `press(key, columns, cursorAtStart, cursorAtEnd)`.
- It answers with `stepped()` (bring `index` into view) and `done()` (close).
A part with a list of its own takes `services.wallpaper.groups`, `find(query, group, shape)`, `shapeOf(path)`, `setWallpaper(path, screenName)` (without a screen: the one of all that have none of their own), `wearEverywhere(path)` (also on those) and `adjust()`.

## The calendar of the user
`services.calendar` holds one file, `~/.local/share/calendars/personal.ics`, that other programs read and write too. A part that draws a month takes two pieces:
- `Planned { calendar: services.calendar; from; to; live }` (days as `YYYY-MM-DD`): `marked.has(day)`, `on(day)`: `[{ title, date, time, until, repeat, remind, fixed }]`; `fixed` ones are only read.
- `DayPage { services; live }`, laid over the month: `show(day)`, `write(day, entry or null)`, `rest()` when the panel opens, `shown`. The day and its form are drawn there for every style. Without modules/widgets `can` is false and nothing opens.

## Controllers and power on a settings page
- `services.gamepads`: `hold(true)` when the page opens, `hold(false)` when it goes; the first controller is watched by itself. `letters` (`north`, `east`, `south`, `west`), `keys` (`[{ key, name }]`), lit while `key` is in `down`.
- `services.power.choices`: lists of `{ text, value }`: `awake`, `floor`, `saver`, `programs`; `awakeNow` with `awakeText` where it is no choice of the list, `awakeEnd`; `span(seconds)`, `remaining(seconds)`, `addProgram(name)`.
