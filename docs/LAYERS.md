# Layers: what the styles take from the engine, and what they still do themselves

Written by `tools/layers`; do not change it by hand. The engine is `shell/profiles/services` and `shell/pieces`, the drawing
`prototype/profiles/{slots,styles}`. `default` is mostly Caelestia itself: what is empty there it draws from `shell/modules`.

## Services of each part

|part|windows and nothing|only windows|only nothing|default|
|---|---|---|---|---|
|Settings|accent access accounts apps audio battery bluetooth care clock deviceKeys devices diagnostics displays equaliser fonts gamepads hardware i18n inputs known layouts multitasking network power printers privacy profile security session sound sounds storage system taskbar timelang updates wallpaper whatsNew|capture clipboard hotspot magnifier near notifications setups shortcuts terminal tray wm|disks|-|
|altTab|apps i18n session switcher wm|profile|-|-|
|bar|apps audio brightness capture clipboard clock devices i18n layouts network notifications power session taskbar wm|files menuGrab multitasking profile tray weather|bluetooth widgets|clock wm|
|clipboard|clipboard i18n session|-|-|-|
|deck|-|-|clock i18n media network session system taskbar weather|-|
|desktop|-|-|taskbar wallpaper|-|
|emoji|emoji|-|-|-|
|launcher|apps i18n pages profile search session|clock files near system taskbar|accent tray|apps i18n profile|
|layouts|layouts|session|-|-|
|lock|clock displays i18n media power session system weather|profile wallpaper|layouts network notifications|clock i18n session|
|magnifier|magnifier|-|-|-|
|notifications|clock displays i18n notifications session|apps profile taskbar wm|-|-|
|osd|audio brightness displays wm|profile taskbar|-|-|
|polkit|displays i18n polkit session wm|profile|-|-|
|power|i18n session wm|displays profile|system|i18n profile session|
|project|displays|session|-|-|
|quickSettings|audio bluetooth brightness equaliser i18n media network power security session system|battery displays profile taskbar|apps capture clock near notifications|-|
|recorder|capture i18n session system wm|audio clock|-|-|
|run|-|apps i18n run session|-|-|
|screenshot|capture i18n session wm|profile|-|-|
|shared pieces|apps i18n notifications profile session system|audio bluetooth capture clock hotspot near network polkit power wallpaper weather|media taskbar|-|
|shortcuts|shortcuts|-|-|-|
|snap|-|apps i18n multitasking profile session wm|-|-|
|taskView|apps i18n overview session wm|profile wallpaper|-|-|
|wallpaper|i18n wallpaper|profile|session taskbar|i18n wallpaper|
|widgets|i18n session widgets|profile taskbar|-|-|

Only `windows` takes: files hotspot menuGrab run setups terminal. Only `nothing`: disks.

No style takes: firstStart (AgainBody.qml, FirstStartHost.qml, AgainPage.qml); games (Extras.qml, GamesBody.qml, GamesPage.qml); openAgain (AgainBody.qml, Extras.qml, AgainPage.qml); touch (Extras.qml, TouchBody.qml, other services).

## The same behaviour, written more than once

Best saving for least danger first; those at the top are done. Lines: the same in both files, in runs of four and more; so many
stand once too often. A sum written with other words is not counted.

|behaviour|belongs into|where|lines|may break|
|---|---|---|---|---|
|Alt+Tab: order of use, choice, rows, keys, pointer at rest|done: `services.switcher`|`services/switcher.qml:54` `slots/altTab/windows/AltTabContent.qml:48` `slots/altTab/nothing/AltTabContent.qml:54`|756 fewer, 278 in the engine|-|
|Task view: desktops and windows shown, rows, drop on a desktop or another screen|done: `services.overview`|`services/overview.qml:37` `slots/taskView/windows/TaskViewContent.qml:50` `slots/taskView/nothing/TaskViewContent.qml:48`|250 fewer, 95 in the engine|-|
|Choice of a wallpaper: list, groups, search, preview and back|done: `services.wallpaper.choice`|`services/WallpaperChoice.qml:51` `slots/wallpaper/default/Surface.qml:85` `slots/wallpaper/windows/Surface.qml:85` `slots/wallpaper/nothing/Walls.qml:35`|436 fewer, 175 in the engine|-|
|Game controller page: letters of the maker, who holds it, list of keys|done: `services.gamepads`|`services/gamepads.qml:20` `styles/nothing/settings/pages/ControllerPage.qml:32` `styles/windows/settings/pages/ControllerPage.qml:20` `shell/modules/nexus/pages/hardware/ControllersPage.qml:27`|83 fewer, 25 in the engine|-|
|Power page: times in words, lists of choices|done: `services.power.choices`|`services/PowerChoices.qml:35` `styles/nothing/settings/pages/PowerPage.qml:16` `styles/windows/settings/pages/PowerPage.qml:11`|58 fewer, 54 in the engine|-|
|Icons of the desktop: places, selection, drag, renaming, menu, questions|done: `shell/pieces/desktop`|`shell/pieces/desktop/DesktopIcons.qml:513` `slots/desktop/default/Surface.qml:9` `slots/desktop/windows/Surface.qml:17` `slots/desktop/nothing/Surface.qml:40`|moved, the styles have only a skin|-|
|Way of a panel in and out, and when it is built|done: `shell/pieces`|`shell/pieces/PanelWay.qml:35` `shell/pieces/PanelKeeper.qml:31` `styles/nothing/PanelMotion.qml:5` `styles/windows/PanelMotion.qml:5`|159 fewer|-|
|Lights page: level, colour, zone of a lamp|`services.hardware`|`styles/nothing/settings/pages/LightsPage.qml:65` `styles/windows/settings/pages/LightsPage.qml:62`|68|a slider that sends too often to the keyboard|
|Language page: names sorted, one language for each country, the desktop follows|`services.timelang`|`styles/nothing/settings/pages/LanguagePage.qml:34` `styles/windows/settings/pages/LanguagePage.qml:27`|57|the desktop follows only when the system took the language|
|Question for the password: on which screen, stays there, goes when locked|`services.polkit`|`slots/polkit/nothing/Surface.qml:30` `slots/polkit/windows/Surface.qml:27`|56|passwords: needs a second pair of eyes|
|List of key combinations: search, groups, wait for a new one|`services.shortcuts`|`slots/shortcuts/nothing/Surface.qml:24` `slots/shortcuts/windows/Surface.qml:26`|52|the waiting row must keep the keyboard|

## Over the border, and why

`tools/layers --look` says every new one. No hook, nothing is blocked.

|file|what|times|why|
|---|---|---|---|
|`prototype/profiles/styles/nothing/glyph/Signs.qml`|starts a program or touches a file|1|right: reads the shapes of its own icons, which only this style has|
|`shell/profiles/ProfileHost.qml`|compares the name of a style|2|one right, `default` is the base; one to do: the grey of `nothing` belongs into its profile file|
|`shell/profiles/ProfileManager.qml`|compares the name of a style|3|right: `default` is Caelestia without a style, not one more style|
|`prototype/profiles/ProfileManager.qml`|compares the name of a style|2|right: `default` is Caelestia without a style, not one more style|
|`shell/modules/nexus/pages/styles/StylesBridge.qml`|compares the name of a style|2|right: `default` stands first in the list of styles|
|`shell/profiles/services/accent.qml`|compares the name of a style|1|right: `default` is Caelestia without a style, not one more style|
|`shell/profiles/services/setups.qml`|compares the name of a style|1|right: `default` is Caelestia without a style, not one more style|
|`modules/terminals/hook.py`|compares the name of a style|1|right: `default` is Caelestia without a style, not one more style|
|`modules/files/apply.py`|compares the name of a style|9|to do: columns, colours and rows of Dolphin belong into the profile file|
|`modules/apps/apply.py`|compares the name of a style|2|to do: the look of GTK and Qt programs belongs into the profile file|
|`modules/icons/apply.py`|compares the name of a style|1|to do: whether icons lose their colour belongs into the profile file|
|`modules/terminal/hook.py`|compares the name of a style|1|to do: the look of the terminal belongs into the profile file|
|`plugins/explorer/explorer.cpp`|compares the name of a style|3|to do: Dolphin's plugin knows three looks; a style of the user gets none|
