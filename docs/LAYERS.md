# Layers: what the styles take from the engine, and what they still do themselves

Written by `tools/layers`; do not change it by hand. The engine is `shell/profiles/services` and `shell/pieces`, the drawing
`prototype/profiles/{slots,styles}`. `default` is mostly Caelestia itself: what is empty there it draws from `shell/modules`.

## Services of each part

|part|windows and nothing|only windows|only nothing|default|
|---|---|---|---|---|
|Settings|accent multitasking profile taskbar wallpaper|access accounts apps audio battery bluetooth capture care clipboard clock deviceKeys devices diagnostics displays equaliser fonts hardware hotspot i18n inputs known layouts magnifier near network notifications power printers privacy security session setups shortcuts sound sounds storage system terminal timelang tray updates whatsNew wm|-|-|
|altTab|i18n|profile|apps wm|-|
|bar|apps audio brightness capture clipboard clock devices i18n layouts network notifications power session taskbar wm|files menuGrab profile tray weather|bluetooth widgets|clock wm|
|clipboard|clipboard i18n|-|-|-|
|deck|-|-|clock i18n media network system taskbar weather wm|-|
|desktop|-|-|taskbar wallpaper|-|
|emoji|emoji|-|-|-|
|launcher|apps i18n pages search session|clock files near system taskbar|accent profile tray|apps i18n profile|
|layouts|layouts|session|-|-|
|lock|clock power system|media profile wallpaper|layouts network notifications|clock i18n session|
|magnifier|magnifier|-|-|-|
|notifications|clock displays i18n notifications|apps session|-|-|
|osd|-|profile taskbar|-|-|
|polkit|-|profile|-|-|
|power|i18n session|-|system wm|profile session|
|project|displays|session|-|-|
|quickSettings|audio bluetooth brightness equaliser i18n media near network power security session system|battery displays|apps capture clock notifications|-|
|recorder|capture i18n system|audio clock|-|-|
|run|-|apps i18n run session|-|-|
|screenshot|capture i18n wm|-|-|-|
|shared pieces|apps i18n notifications profile system taskbar wm|audio bluetooth clock network power session wallpaper weather|accent media|-|
|shortcuts|shortcuts|-|-|-|
|snap|-|apps i18n multitasking session wm|-|-|
|taskView|i18n wm|wallpaper|-|-|
|wallpaper|wallpaper|profile|i18n taskbar|-|
|widgets|i18n widgets|-|-|-|

Only `windows` takes: access accounts battery care deviceKeys diagnostics files fonts hardware hotspot inputs known menuGrab printers privacy run setups sound sounds storage terminal timelang updates whatsNew. Only `nothing`: -.

No style takes: disks (DisksPage.qml, VolumePage.qml); firstStart (AgainBody.qml, FirstStartHost.qml, AgainPage.qml); gamepads (PadTest.qml); games (Extras.qml, GamesBody.qml, GamesPage.qml); moveIn (MoveInPage.qml); openAgain (AgainBody.qml, Extras.qml, AgainPage.qml); overview (OverviewContent.qml); polkit (PasswordContent.qml, PasswordSurface.qml, other services); switcher (SwitcherContent.qml, SwitcherSurface.qml); touch (Extras.qml, TouchBody.qml, other services).

## The same behaviour, written more than once

Best saving for least danger first; those at the top are done. Lines: the same in both files, in runs of four and more; so many
stand once too often. A sum written with other words is not counted.

|behaviour|belongs into|where|lines|may break|
|---|---|---|---|---|
|Alt+Tab: order of use, choice, rows, keys, pointer at rest|done: `services.switcher`|`services/switcher.qml:53` `slots/altTab/windows/AltTabContent.qml:8` `slots/altTab/nothing/AltTabContent.qml:12`|756 fewer, 278 in the engine|-|
|Task view: desktops and windows shown, rows, drop on a desktop or another screen|done: `services.overview`|`services/overview.qml:36` `slots/taskView/windows/TaskViewContent.qml:10` `slots/taskView/nothing/TaskViewContent.qml:12`|250 fewer, 95 in the engine|-|
|Choice of a wallpaper: list, groups, search, preview and back|done: `services.wallpaper.choice`|`services/WallpaperChoice.qml:55` `slots/wallpaper/default/Surface.qml:9` `slots/wallpaper/windows/Surface.qml:9` `slots/wallpaper/nothing/Walls.qml:18`|436 fewer, 175 in the engine|-|
|Game controller page: letters of the maker, who holds it, list of keys|done: `services.gamepads`|`services/gamepads.qml:19` `styles/windows/settings/pages/ControllerPage.qml:66` `shell/modules/nexus/pages/hardware/ControllersPage.qml:76`|83 fewer, 25 in the engine|-|
|Power page: times in words, lists of choices|done: `services.power.choices`|`services/PowerChoices.qml:65` `styles/windows/settings/pages/PowerPage.qml:11`|58 fewer, 54 in the engine|-|
|Icons of the desktop: places, selection, drag, renaming, menu, questions|done: `shell/pieces/desktop`|`shell/pieces/desktop/DesktopIcons.qml:314` `slots/desktop/default/Surface.qml:9` `slots/desktop/windows/Surface.qml:17` `slots/desktop/nothing/Surface.qml:40`|moved, the styles have only a skin|-|
|Way of a panel in and out, and when it is built|done: `shell/pieces`|`shell/pieces/PanelWay.qml:36` `shell/pieces/PanelKeeper.qml:32` `styles/nothing/PanelMotion.qml:5` `styles/windows/PanelMotion.qml:5`|159 fewer|-|
|Question for the password: on which screen, stays there, goes when locked, what is typed|done: `shell/pieces`|`shell/pieces/PasswordSurface.qml:39` `shell/pieces/PasswordContent.qml:45` `slots/polkit/nothing/Surface.qml:10` `slots/polkit/windows/Surface.qml:9`|some 130 fewer|-|
|List of key combinations: search, groups, wait for a new one|done: `shell/pieces`|`shell/pieces/ShortcutChoice.qml:17` `slots/shortcuts/nothing/Surface.qml:19` `slots/shortcuts/windows/Surface.qml:21`|moved, the styles have only a skin|-|

## Over the border, and why

`tools/layers --look` says every new one. No hook, nothing is blocked.

|file|what|times|why|
|---|---|---|---|
|`prototype/profiles/styles/nothing/glyph/Signs.qml`|starts a program or touches a file|1|right: reads the shapes of its own icons, which only this style has|
|`prototype/profiles/styles/windows/MicaTextures.qml`|starts a program or touches a file|1|right: has the texture of its own windows painted, which only this style has|
|`shell/profiles/ProfileManager.qml`|compares the name of a style|1|right: `default` is Caelestia without a style, not one more style|
|`shell/profiles/profileRules.js`|compares the name of a style|1|right: `default` is Caelestia without a style, not one more style|
|`shell/modules/nexus/pages/styles/StylesBridge.qml`|compares the name of a style|2|right: `default` stands first in the list of styles|
|`shell/profiles/services/accent.qml`|compares the name of a style|1|right: `default` is Caelestia without a style, not one more style|
|`shell/profiles/services/setups.qml`|compares the name of a style|1|right: `default` is Caelestia without a style, not one more style|
|`modules/hooks.py`|compares the name of a style|1|right: `default` is Caelestia without a style, not one more style|
