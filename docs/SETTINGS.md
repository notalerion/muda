# Settings App Kit Architecture (`shell/modules/nexus/`)

Every settings page lives **once** in `shell/modules/nexus/pages/` and declares **what** to show (sections, labels, values, bindings to `Config`/`Audio`/`Nmcli`/`SysInfo`). A style kit under `styles/<style>/settings/` declares **how** to draw the window frame, navigation pane, and controls. When no kit is active (or a kit omits a control or fails to load), Nexus renders Caelestia's built-in UI unchanged.

## 1. Folder Layout & Discovery (Zero Edits per New Style)

|Path|Role|Imports allowed|
|---|---|---|
|`shell/modules/nexus/SettingsKit.qml`|Singleton holding active `kit`, `tokens`, `strings` (translated via `Caelestia.I18n`), `activeStyle`, `componentUrl(name)`, `icon(materialName)`|Caelestia `shell/` internal|
|`shell/profiles/ProfileHost.qml`|Hooks active profile changes (`onProfileCommitted`, `onModeChangedByUser`, `onProfileUnloaded`) to `SettingsKit.apply(...)` or `SettingsKit.reset()`|Caelestia `shell/` internal|
|`styles/<style>/settings/Kit.qml`|Style kit entry (`QtObject`): `tokens`, `controls` map, `icon(materialName)`, layout metrics (`navWidth`, `maxContentWidth`, `cardRadius`, `groupedRadius`, `cardColor`, `cardBorderColor`, `cardBorderWidth`, `bg`, `fg`, `subfg`, `accent`, `accentFg`, `sectionColor`)|Pure `QtQuick`, `QtQuick.*` (`Controls`, `Layouts`, `Shapes`, `Effects`), `Quickshell` (passes `check.sh`; zero `Caelestia.*`/`qs.*`)|
|`styles/<style>/settings/<Control>.qml`|Any subset of kit control overrides (partial kits allowed; omitted controls fall back to Caelestia)|Same as `Kit.qml`|
|`styles/<style>/settings/qmldir`|Lists every `.qml` in `styles/<style>/settings/` (required by Quickshell)|n/a|

Adding a new style's settings look (shipped or user-installed under `~/.config/muda/styles/<name>/settings/` via S3) adds files only—no edits to `shell/modules/nexus/**`. `SettingsKit` loads `Kit.qml` on active profile switch (zero work when no kit exists) and falls back cleanly to `kit = null` on any load error. There is **no** duplicate settings page under `slots/settings/`.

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
|`ToggleRow` (`common/ToggleRow.qml`)|Core|`text`, `subtext`, `checked`, `enabled`, `first`, `last`, `strings`, `toggled()`|Keeps `alias bg`; kit draws switch + translated On/Off text|
|`SliderRow` (`common/SliderRow.qml`)|Core|`icon`, `label`, `valueLabel`, `value`, `enabled`, `first`, `last`, `moved(real)`|Wheel scroll + slider|
|`RowButton` (`common/RowButton.qml`)|Core|`icon`, `text`, `subtext`, `trailingIcon`, `disabled`, `first`, `last`, `clicked(event)`|Covers `NavRow` (`common/NavRow.qml:3`); keeps `alias subLabel`|
|`OptionRow` (`common/AudioDeviceList.qml`)|Core|`active`, `label`, `icon`, `strings`, `activate()`|Selectable list row (radio button + translated Default badge); fallback uses kit text/accent colors|
|`ItemList` (`common/ItemList.qml`)|Core|`showList`, `placeholderIcon`, `placeholderText`, `extraHeight`, `model`, `delegate`, `useKitChrome`, `first`, `last`|Keeps `alias list` (`ListView`); placeholder uses `kit.subfg` when `kitStyled`|
|`InfoRow` (`common/InfoRow.qml`)|Core|`label`, `subtext`, `value`, `icon`, `iconColour`, `leadingComponent`, `first`, `last`|Key/value row (`AboutPage`)|
|`SelectRow` (`common/SelectRow.qml`)|Core|`label`, `subtext`, `menuItems`, `active`, `fallbackText`, `fallbackIcon`, `menuOnTop`, `selected(item)`|Dropdown/combo row|
|`StepperRow` (`common/StepperRow.qml`)|Core|`label`, `subtext`, `value`, `from`, `to`, `stepSize`, `moved(real)`|Numeric stepper|
|`TextFieldRow` (`common/TextFieldRow.qml`)|Core|`label`, `subtext`, `value`, `placeholderText`, `errorText`, `maximumLength`, `validate`, `validator`, `smallField`, `valueEdited(string)`, `editingFinished(string)`|Keeps `alias field`|
|`PopupRow` (`common/PopupRow.qml`)|Core|`icon`, `label`, `status`, `keepPopupAsChild`, `content`|Default uses `BlobPopup`; kit uses standard popup/flyout|
|`DialogRowButton`, `ListEditor`, `WallItem`, `AnimatedLogo`|Optional|Existing properties/signals (`DialogRowButton` covers `DialogSelectButton`)|Keep Caelestia chrome until kit overrides them|
|`StackPage`, `NavRow`, `BlobPopup`, `NetworkList`, `EthernetSection`, `DialogSelectButton`|Composed|n/a|Logic or thin wrappers over core controls|

## 3. Icons, Translations & S2 Integration

- **Icons**: Nexus pages pass Material icon names (`"volume_up"`, `"wifi"`, `"palette"`, etc.). Each `Kit.qml` implements `icon(materialName)` to map known names to style-native icons and returns `""` for unknown names (which draws nothing rather than a misleading fallback glyph).
- **Translations**: Kits never hardcode user-visible English strings (`"Settings"`, `"Find a setting"`, `"On"`, `"Off"`, `"Default"`). `SettingsKit.strings` passes `Tr.tr(...)`-translated labels into kit components.
- **S2 ("Styles" page)**: adds one standard Nexus page (`shell/modules/nexus/pages/StylesPage.qml` + entries in `PageRegistry.qml`/`PageCompRegistry.qml`) using the same core controls and `ProfileManager.list()` (S3). Because it is a regular Nexus page, it automatically takes the look of the active profile.

## 4. Rollout Plan

1. **Proof (one real page, Audio)**: `SettingsKit.qml`, `ProfileHost.qml` hook, `Nexus.qml` chrome delegation, core controls for `AudioPage.qml` (`ConnectedRect`, `PageBase`, `SectionHeader`, `SliderRow`, `ToggleRow`, `RowButton`, `ItemList`, `AudioDeviceList`/`OptionRow` — zero edits to `AudioPage.qml`), and Windows 11 kit in `styles/windows/settings/`, verified in the nested compiled shell (dark, light, opposite Caelestia scheme, and live `windows -> default` switch) → `@review-` sign-off.
2. **Full `windows` kit**: delegate remaining core controls (`InfoRow`, `SelectRow`, `StepperRow`, `TextFieldRow`, `PopupRow`), complete icon map (~50 page icons), and verify Windows 11 Settings across pages in the nested shell.
3. **`nothing` kit**: add `styles/nothing/settings/` (Glyph monochrome look), verified in the nested shell.
