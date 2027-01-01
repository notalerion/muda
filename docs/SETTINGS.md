# Settings App Kit Architecture (`shell/modules/nexus/`)

Every settings page lives **once** in `shell/modules/nexus/pages/` and declares **what** to show (sections, labels, values, bindings to `Config`/`Audio`/`Nmcli`/`SysInfo`). A style kit under `styles/<style>/settings/` declares **how** to draw the window frame, navigation pane, and controls. When no kit is active (or a kit omits a control or fails to load), Nexus renders Caelestia's built-in UI unchanged.

## 1. Folder Layout & Discovery (Zero Edits per New Style)

The shipped kits lie in `prototype/profiles/styles/{windows,nothing}/settings/`; `styles/<style>/` below is short for a style's folder.

|Path|Role|Imports allowed|
|---|---|---|
|`shell/modules/nexus/SettingsKit.qml`|Singleton holding active `kit`, `tokens`, `strings` (translated via `Caelestia.I18n`), `activeStyle`, `componentUrl(name)`, `icon(materialName)`|Caelestia `shell/` internal|
|`shell/profiles/ProfileHost.qml`|Hooks active profile changes (`onProfileCommitted`, `onModeChangedByUser`, `onProfileUnloaded`) to `SettingsKit.apply(...)` or `SettingsKit.reset()`|Caelestia `shell/` internal|
|`styles/<style>/settings/Kit.qml`|Style kit entry (`QtObject`): `tokens`, `controls` map, `icon(materialName)`, layout metrics (`navWidth`, `maxContentWidth`, `cardRadius`, `groupedRadius`, `cardColor`, `cardBorderColor`, `cardBorderWidth`, `bg`, `fg`, `subfg`, `accent`, `accentFg`, `sectionColor`)|Pure `QtQuick`, `QtQuick.*` (`Controls`, `Layouts`, `Shapes`, `Effects`), `Quickshell` (passes `check.sh`; zero `Caelestia.*`/`qs.*`)|
|`styles/<style>/settings/<Control>.qml`|Any subset of kit control overrides (partial kits allowed; omitted controls fall back to Caelestia)|Same as `Kit.qml`|
|`styles/<style>/settings/qmldir`|Lists every `.qml` in `styles/<style>/settings/` (required by Quickshell)|n/a|

Adding a new style's settings look (shipped or user-installed under `~/.config/muda/styles/<name>/settings/`) adds files only—no edits to `shell/modules/nexus/**`. `SettingsKit` loads `Kit.qml` on active profile switch (zero work when no kit exists) and falls back cleanly to `kit = null` on any load error. There is **no** duplicate settings page under `slots/settings/`.

## 2. Chrome & Control Contracts (`shell/modules/nexus/`)

Every control keeps its existing public properties, signals, and critical aliases (`flickable`, `list`, `bg`, `subLabel`) so zero pages in `shell/modules/nexus/pages/` need edits. When `SettingsKit.componentUrl(name)` is non-empty, the control mounts a `Loader` passing `control: root` and reactive `Binding`s for `kit: SettingsKit.kit`, `tokens: SettingsKit.tokens`, and `strings: SettingsKit.strings`, and hides its Caelestia default body.

**Partial-kit contrast rule**: `ConnectedRect` defaults `useKitChrome: false`. Only rows whose body is styled by the kit (via a kit control or kit text colors) opt in with `useKitChrome: true`. Any row without a kit override keeps Caelestia's card surface matching its Caelestia text color, preventing unreadable contrast when kit polarity (e.g., Windows light) differs from Caelestia's scheme (e.g., dark).

|Control (`shell/modules/nexus/`)|Tier|Public contract passed via `control`|Notes / preserved aliases|
|---|---|---|---|
|`WindowFrame` (`Nexus.qml`)|Chrome|`nState`, `pages` (`PageRegistry.pages`), `pageContent` (`Pages`), `strings`, `closeRequested()`, `popOutRequested()`|`closeRequested` strictly closes (`root.close()`); default: `BlobGroup` + `BlobInvertedRect` + `NavPane`|
|`NavPane` (`NavPane.qml`)|Chrome|`nState` (`currentPageIdx`, `searchOpen`), `pages` (`PageRegistry.pages`), `strings`|Embedded inside `WindowFrame`|
|`ConnectedRect` (`common/ConnectedRect.qml`)|Core|`first`, `last`, `useKitChrome`, `color`|Paints kit card chrome only when `SettingsKit.active && useKitChrome`|
|`PageBase` (`common/PageBase.qml`)|Core|`title`, `nState`, `isSubPage`, `cappedWidth`, `contentChild`|Keeps `alias flickable` (`AppsPage.qml:81`, `BarStatusIcons.qml:60`); delegates header bar to kit|
|`SectionHeader` (`common/SectionHeader.qml`)|Core|`text`, `first`|Section heading above row groups (`kit.sectionColor`)|
|`ToggleRow` (`common/ToggleRow.qml`)|Core|`text`, `subtext`, `checked`, `enabled`, `first`, `last`, `strings`, `ticks`, `toggled()`|Keeps `alias bg`; kit draws switch + translated On/Off text; `ticks` for one of several things to choose: a check box in front, no switch|
|`SliderRow` (`common/SliderRow.qml`)|Core|`icon`, `label`, `valueLabel`, `value`, `enabled`, `first`, `last`, `moved(real)`|Wheel scroll + slider|
|`RowButton` (`common/RowButton.qml`)|Core|`icon`, `text`, `subtext`, `trailingIcon`, `disabled`, `first`, `last`, `clicked(event)`|Covers `NavRow` (`common/NavRow.qml:3`); keeps `alias subLabel`|
|`OptionRow` (`common/OptionRow.qml`)|Core|`active`, `label`, `icon`, `strings`, `activate()`|Selectable list row (radio button + translated Default badge); fallback uses kit text/accent colors|
|`ItemList` (`common/ItemList.qml`)|Core|`showList`, `placeholderIcon`, `placeholderText`, `extraHeight`, `model`, `delegate`, `useKitChrome`, `first`, `last`|Keeps `alias list` (`ListView`); placeholder uses `kit.subfg` when `kitStyled`|
|`InfoRow` (`common/InfoRow.qml`)|Core|`label`, `subtext`, `value`, `icon`, `iconColour`, `leadingComponent`, `first`, `last`|Key/value row (`AboutPage`)|
|`SelectRow` (`common/SelectRow.qml`)|Core|`label`, `subtext`, `menuItems`, `active`, `fallbackText`, `fallbackIcon`, `menuOnTop`, `selected(item)`|Dropdown/combo row|
|`StepperRow` (`common/StepperRow.qml`)|Core|`label`, `subtext`, `value`, `from`, `to`, `stepSize`, `moved(real)`|Numeric stepper|
|`TextFieldRow` (`common/TextFieldRow.qml`)|Core|`label`, `subtext`, `value`, `placeholderText`, `errorText`, `maximumLength`, `validate`, `validator`, `smallField`, `secret`, `valueEdited(string)`, `accepted(string)`, `editingFinished(string)`|Keeps `alias field`|
|`FoldRow` (`common/FoldRow.qml`)|Core|`icon`, `text`, `subtext`, `value`, `bad`, `actions`, `acts` (when default shows them), `open`, `trailingIcon`, `clicked()`|A row that opens in its place; its child is what is inside|
|`Headline` (`common/Headline.qml`)|Optional|`text`, `subtext`|What a page is about, large|
|`StateHead` (`common/StateHead.qml`)|Optional|`icon`, `mark`, `text`, `subtext`, `level` (-1: no bar), `bad`, `actions` `[{ text, main, off, run }]`|How it stands, large, with what one can do|
|`DesktopWays` (`common/DesktopWays.qml`)|Optional|`value`, `picked(value)`|How the screens share the desktops, as pictures; only where the kit draws it|
|`TimesRow` (`common/TimesRow.qml`)|Optional|`events` `[{ key, title, seconds }]`, `picked(key, seconds)`|Several times on one line; without it a `ChoiceRow` for each|
|`LevelRow`, `LevelBar`, `GraphRow` (`common/`)|Optional|`headline`, `detail`, `level`; `level`, `empty`; `label`, `source`, `which`|How full something is; a course over time|
|`PopupRow` (`common/PopupRow.qml`)|Core|`icon`, `label`, `status`, `keepPopupAsChild`, `content`|Default uses `BlobPopup`; kit uses standard popup/flyout|
|`DialogRowButton`, `ListEditor`, `WallItem`, `AnimatedLogo`|Optional|Existing properties/signals (`DialogRowButton` covers `DialogSelectButton`)|Keep Caelestia chrome until kit overrides them|
|`Group`, `ChoiceRow`, `ChipRow`, `PickRow`, `SearchRow`, `ConfirmRow`, `StackPage`, `NavRow`, `BlobPopup`, `NetworkList`, `QrPicture`, `DialogSelectButton`|Composed|n/a|Logic or thin wrappers over core controls|

## 3. Icons, Translations & the Styles page

- **Icons**: Nexus pages pass Material icon names (`"volume_up"`, `"wifi"`, `"palette"`, etc.). Each `Kit.qml` implements `icon(materialName)` to map known names to style-native icons and returns `""` for unknown names (which draws nothing rather than a misleading fallback glyph).
- **Translations**: Kits never hardcode user-visible English strings (`"Settings"`, `"Find a setting"`, `"On"`, `"Off"`, `"Default"`). `SettingsKit.strings` passes `Tr.tr(...)`-translated labels into kit components.
- **"Styles" page**: one standard Nexus page (`shell/modules/nexus/pages/StylesPage.qml` + one entry in `PageRegistry.qml`, the one list of pages: name, file, label, search words) using the same core controls and `ProfileManager.list()` . Because it is a regular Nexus page, it automatically takes the look of the active profile.
