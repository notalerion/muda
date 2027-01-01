# Layers: what the styles take from the engine, and what they still do themselves

Written by `tools/layers`; do not change it by hand. The engine is `shell/profiles/services` and `shell/pieces`, the drawing
`prototype/profiles/{slots,styles}`. `default` is mostly Caelestia itself: what is empty there it draws from `shell/modules`.

## Services of each part

|part|windows and nothing|only windows|only nothing|default|
|---|---|---|---|---|
|Settings|accent access clock multitasking profile taskbar wallpaper|accounts apps audio bluetooth capture care clipboard devices diagnostics displays hardware i18n layouts magnifier network notifications power privacy security session setups shortcuts storage system timelang tray twice updates wm|-|-|
|altTab|i18n|profile|apps wm|-|
|ask|-|-|-|-|
|bar|apps audio brightness capture clipboard clock devices i18n layouts network notifications power session taskbar wm|elsewhere files menuGrab profile programPlaces tray weather|bluetooth widgets|clock wm|
|cast|cast|session|-|-|
|clipboard|clipboard|i18n|-|-|
|deck|-|-|clock i18n media network system taskbar weather wm|-|
|desktop|-|-|taskbar wallpaper|-|
|emoji|emoji|-|-|-|
|launcher|apps i18n pages search session twice|clock files near system taskbar|accent profile tray|apps i18n profile|
|layouts|layouts|session|-|-|
|lock|clock power system|media profile wallpaper|layouts network notifications|clock i18n session|
|magnifier|magnifier|-|-|-|
|notifications|clock i18n notifications|apps session|-|-|
|osd|-|profile taskbar|-|-|
|polkit|-|profile|access|-|
|power|i18n session|-|system wm|profile session|
|project|displays|session|-|-|
|quickSettings|audio bluetooth brightness clock equaliser headset i18n layouts media near network power security session system together unheard|access battery displays|apps capture notifications|-|
|recorder|capture i18n system|audio clock games|-|-|
|run|-|apps i18n run session|-|-|
|screenshot|capture i18n wm|-|-|-|
|share|share|-|apps|-|
|shared pieces|access apps clock i18n notifications profile system taskbar wm|audio bluetooth network power session wallpaper weather|media|-|
|shortcuts|shortcuts|-|-|-|
|snap|-|allKeys apps i18n multitasking session wm|-|-|
|taskView|i18n wm|wallpaper|-|-|
|wallpaper|wallpaper|profile|i18n taskbar|-|
|widgets|i18n widgets|-|-|-|

Only `windows` takes: accounts allKeys battery care diagnostics elsewhere files games hardware menuGrab privacy programPlaces run setups storage timelang updates. Only `nothing`: -.

No style takes: asks (AskPart.qml, DesktopHost.qml); batteryUse (PowerPage.qml); bins (DesktopIcons.qml, other services); calendar (Widget.qml, Alarms.qml, DateTimePage.qml); camera (CameraPage.qml); chargerSide (PowerPage.qml, other services); cleaner (DevicePage.qml, other services); closedWindows (AgainPage.qml, other services); codes (CaptureHost.qml, other services); dataUse (NetworkPage.qml); deviceKeys (HardwarePage.qml, InputPage.qml, SpecialKeysPage.qml); disks (DisksPage.qml, StoragePage.qml, VolumePage.qml); firstStart (FirstStartHost.qml, AgainPage.qml, other services); fonts (FontSample.qml, FontPage.qml, FontsPage.qml); fullScreens (Extras.qml); gamepads (PadTest.qml); hotspot (NetworkPage.qml, HotspotPage.qml, QuickSwitches.qml); inputs (InputPage.qml, UtilitiesPanel.qml, KnownPage.qml); internet (Engine.qml, InternetPage.qml); known (KnownPage.qml, other services); microphone (DevicePage.qml); moveIn (MoveInPage.qml); nightLight (DisplayPage.qml, other services); offers (AppChooser.qml, AskPart.qml); openAgain (Extras.qml, AgainPage.qml, other services); overview (OverviewContent.qml); polkit (Board.qml, PasswordContent.qml, PasswordSurface.qml); printers (PrintersPage.qml, KnownPage.qml, other services); programData (AppInfo.qml); rights (AppInfo.qml); roomLight (DisplayPage.qml, Toggles.qml, QuickSwitches.qml); rotation (DisplayPage.qml, Toggles.qml, QuickSwitches.qml); scanner (PrintersPage.qml); silentMicrophone (SecurityStatus.qml, WatchSigns.qml); sound (AppVolumes.qml, DevicePage.qml, other services); soundNames (AudioPage.qml, DevicePage.qml, other services); sounds (AppVolumes.qml, other services); startups (**nobody**); switcher (SwitcherContent.qml, SwitcherSurface.qml); talkKey (SecurityStatus.qml, Wrapper.qml, ValueShown.qml); telephoneSound (BtDeviceInfo.qml); terminal (TerminalPage.qml); touch (Extras.qml, TouchPage.qml, other services); walkAway (AccountsPage.qml, other services); whatsNew (UpdatesPage.qml, WhatsNewHost.qml, other services).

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
