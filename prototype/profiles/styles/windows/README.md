# `styles/windows/` — Shared Windows 11 Style API

Import from any `slots/<slot>/windows/*.qml` part with:

```qml
import "../../../styles/windows"
```

All QML files in `styles/windows/` use only `QtQuick`, `QtQuick.*`, `Quickshell`, and `Quickshell.Wayland` (enforced by `prototype/profiles/check.sh`). Keep upstream GPL-3.0 notices on adapted/copied code and MIT notice (`icons/LICENSE-MIT.txt`) on `fluentui-system-icons` glyphs.

## Connecting `tokens`, `services`, and `bus`

In each `slots/<slot>/windows/Surface.qml`, sync the style singletons (`Looks` and `WIcons`) to the slot inputs:

```qml
Component.onCompleted: Looks.sync(root.tokens, root.services, root.bus)
onTokensChanged: Looks.sync(root.tokens, root.services, root.bus)
Connections {
    target: root.services?.profile ?? null
    function onModeChanged(): void {
        Looks.sync(root.tokens, root.services, root.bus);
    }
}
```

## Singletons (`qmldir`)

- **`Looks`** (`Looks.qml`)
  - Context: `tokens`, `services`, `bus`, `sync(tokens, services, bus)`
  - Theme flags: `dark` (`bool`), `accentColor` (`color`), `transparencyEnabled` (`bool`), `iconsPath` (`string`, URL to `styles/windows/icons`)
  - Alpha helpers: `backgroundTransparency`, `panelBackgroundTransparency`, `panelLayerTransparency`, `contentTransparency`, `applyBackgroundTransparency(col)`, `applyContentTransparency(col)`
  - Palettes: `darkColors`, `lightColors`, `colors` (`shadow`, `ambientShadow`, `bgPanelFooterBase`, `bgPanelFooterBackground`, `bgPanelFooter`, `bgPanelBodyBase`, `bgPanelBody`, `bgPanelSeparator`, `bg0Base`, `bg0`, `bg0Border`, `bg1Base`, `bg1`, `bg1Hover`, `bg1Active`, `bg1Border`, `bg2Base`, `bg2`, `bg2Hover`, `bg2Active`, `bg2Border`, `subfg`, `fg`, `fg1`, `inactiveIcon`, `link`, `controlBgInactive`, `controlBg`, `controlBgHover`, `controlFg`, `inputBg`, `danger`, `dangerActive`, `warning`, `accent`, `accentHover`, `accentActive`, `accentUnfocused`, `accentFg`, `selection`, `selectionFg`)
  - Metrics & typography: `radius` (`none`, `small`, `medium`, `large`, `xLarge`), `font` (`family.ui`, `weight.{thin,regular,strong,stronger,strongest}`, `pixelSize.{normal,large,larger,xlarger}`, `variableAxes.ui`)
  - Animations: `transition` (`velocity`, `easing.bezierCurve.{easeInOut,easeIn,easeOut}`, `Component` properties: `color`, `opacity`, `resize`, `enter`, `exit`, `move`, `rotate`, `anchor`, `longMovement`, `scroll`)
- **`WIcons`** (`WIcons.qml`)
  - Reactive icon names (from `services` synced via `Looks.sync`, or `WIcons.services`): `internetIcon`, `batteryIcon`, `batteryLevelIcon`, `volumeIcon`, `micIcon`, `bluetoothIcon`, `nightLightIcon`, `notificationsIcon`, `powerProfileIcon`
  - Helpers: `pathForName(iconName)`, `wifiIconForStrength(strength)`, `audioDeviceIcon(node)`, `audioAppIcon(node)`, `bluetoothDeviceIcon(device)`, `fluentFromMaterial(icon)`, `guessIconForName(name)` (maps store/shop to `"shopping-bag"`, no Microsoft marks)
- **`ColorUtils`** (`ColorUtils.qml`): `colorWithHueOf`, `colorWithSaturationOf`, `colorWithLightness`, `colorWithLightnessOf`, `adaptToAccent`, `mix`, `transparentize`, `applyAlpha`, `isDark`, `clamp01`, `solveOverlayColor`
- **`StringUtils`** (`StringUtils.qml`): `format`, `getDomain`, `getBaseUrl`, `shellSingleQuoteEscape`, `splitMarkdownBlocks`, `escapeBackslashes`, `wordWrap`, `cleanMusicTitle`, `friendlyTimeForSeconds`, `escapeHtml`, `cleanCliphistEntry`, `stringListContainsSubstring`, `cleanPrefix`, `cleanOnePrefix`, `toTitleCase`
- **`DateUtils`** (`DateUtils.qml`): `getFirstDayOfWeek(date, firstDay)`, `sameDate(d1, d2)`, `getIthDayDateOfSameWeek(date, i, firstDay)`
- **`NotificationUtils`** (`NotificationUtils.qml`): `findSuitableMaterialSymbol(summary)`, `getFriendlyNotifTimeString(timestamp)`, `processNotificationBody(body, appName)`

## Icons & Avatars

- **`FluentIcon.qml`**: `required string icon`, `bool filled: false`, `bool monochrome: true` (alias `isMask`), `int implicitSize: 20`, `color color: Looks.colors.fg`, `string fallback: icon`, `url source` (resolves `${Looks.iconsPath}/${icon}${filled ? "-filled" : ""}.svg`, falling back to `Quickshell.iconPath(fallback, true)`). Pure `QtQuick` + `QtQuick.Effects` (`MultiEffect` alpha mask when `monochrome` is true; no Kirigami import).
- **`Glyphs.qml`** (singleton) and `FluentIcon { genuine: true }`: the glyph of Segoe Fluent Icons from the owner's private Windows files (`~/.local/share/muda/private`, or `MUDA_ICON_FONT`), at its real size (16 in quick settings). Without that font the free icon is drawn at the same visible size. The font is never in git. Add a name to `codes` to use it.
- `accessibility`, `color`, `laptop`, `more`, `project` (projection_screen), `speaker-settings`, `zoom-in`, `wrench`: `ic_fluent_*_20_regular` of `@fluentui/svg-icons` 1.1.300 (MIT), unchanged.
- `snip-rectangle` (square_add), `snip-window` (window), `snip-full-screen` (screenshot): `ic_fluent_*_16_regular`; `person-picture` (person): `ic_fluent_person_48_filled`; `sleep` (weather_moon) and `hibernate` (clock): `ic_fluent_*_20_regular`; `scan-text` (scan_text) and `snip-freeform` (lasso): `ic_fluent_*_20_regular`; all of `microsoft/fluentui-system-icons` (MIT), unchanged.
- **`WAppIcon.qml`**: `required string iconName`, `bool separateLightDark: false`, `bool tryCustomIcon: true`, `real implicitSize: 26`, `color color: Looks.colors.fg`, `string fallback: iconName`, `var services: Looks.services`. Resolves custom SVG in `Looks.iconsPath`, `services.apps.iconFor(iconName)`, or `Quickshell.iconPath(fallback, true)`.
- **`WUserAvatar.qml`**: `StyledImage` circular avatar (`source`, `list<string> fallbacks`, `size sourceSize: Qt.size(32, 32)`).
- **`icons/weather/*.png`**: Color pictures of `microsoft/fluentui-emoji` (MIT, `LICENSE-MIT.txt` beside them), rendered at 128 px because Qt does not draw the filters of the SVG files. `partly-cloudy-night` puts their crescent moon and cloud together, as Windows does. The set has no usable fog (a square), so fog shows the cloud. Use `WIcons.weatherPicture(name, WIcons.isNight)`.
- **`icons/*.svg`**: Verified MIT `fluentui-system-icons` glyphs only. All proprietary/brand marks (`corporation`, `store-microsoft*`, `cloudflare*`) and CC-BY-4.0 Figma icons are excluded and replaced by clean MIT SVGs: `start-here.svg` / `start-here-pressed.svg` (3x3 rounded grid), `shopping-bag.svg` / `shopping-bag-filled.svg`, `person.svg` / `person-filled.svg`, `search.svg` / `system-search-{dark,light,checked-dark,checked-light}.svg`, `task-view-{dark,light,pressed-dark,pressed-light}.svg`, and `widgets.svg`. `caption-{minimize,maximize,close,restore}.svg` (title bar menu, flat in Windows too) are `ic_fluent_{subtract,maximize,dismiss,square_multiple}_16_regular` of the same set, unchanged.

## Waffle Looks Controls & Containers (keep Waffle's names & properties)

- **`FluentFrame.qml`**: `color bgColor`, `color borderColor`, `int cornerRadius`
- **`AcrylicRectangle.qml`**: `bool shiny`, `color borderColor`, `color internalBorderColor`, `color`, `radius`
- **`AcrylicButton.qml`**: `WButton` + `color colBackgroundBorder`, `color`, `alias border`, `alias shinyColor`
- **`BodyRectangle.qml`**: `Rectangle` (`Looks.colors.bgPanelBody`, fills layout)
- **`FooterRectangle.qml`**: `Rectangle` (`implicitWidth: 358`, `implicitHeight: 47`)
- **`CloseButton.qml`**: `Button` (`alias radius`, danger hover fill, `"dismiss"` `FluentIcon`)
- **`VerticalPageIndicator.qml`**: `bool showArrows`, `int currentIndex`, `int count`; signals `clicked(int index)`, `increasePage()`, `decreasePage()`
- **`WAmbientShadow.qml`**: `required var target`, `border`, `radius`
- **`WRectangularShadow.qml`**: `StyledRectangularShadow` (`required var target`, `blur: 10`, `spread: 2`, `offset: Qt.vector2d(0, 4)`, `color: Looks.colors.shadow`)
- **`WRectangularShadowThis.qml`**: `default Item contentItem`, `Item shadow`
- **`WPane.qml`**: `Item contentItem`, `real radius: Looks.radius.large`, `alias color`, `alias border`, `alias borderColor`, `alias borderWidth`
- **`WBarAttachedPanelContent.qml`**: `required Item contentItem`, `real visualMargin: 12`, `int closeAnimDuration: 150`, `bool revealFromSides: false`, `bool revealFromLeft: true`, `bool barAtBottom: true`, `close()`, signal `closed()`
- **`WPanelPageColumn.qml`**: `ColumnLayout` (`spacing: 0`)
- **`WPanelSeparator.qml`**: `Rectangle` (1px `Looks.colors.bgPanelSeparator`)
- **`WButton.qml`**: `Button` (`colBackground`, `colBackgroundHover`, `colBackgroundActive`, `colBackgroundToggled`, `colBackgroundToggledHover`, `colBackgroundToggledActive`, `colForeground`, `colForegroundToggled`, `colForegroundDisabled`, `backgroundOpacity`, `color`, `fgColor`, `horizontalAlignment`, `shouldShowTooltip`, `hoverTimer`, `monochromeIcon`, `buttonSpacing`, `forceShowIcon`, `real iconLeftMargin: 0`, `var altAction`, `var middleClickAction`, `real inset: 0`, `radius`, `topLeftRadius`, `topRightRadius`, `bottomLeftRadius`, `bottomRightRadius`, `border`, signal `hoverTimedOut()`)
- **`WBorderedButton.qml`**: `WButton` (`color colBorder`, `color colBorderToggled`)
- **`WBorderlessButton.qml`**: `Button` (`colBackground`, `colBackgroundHover`, `colBackgroundActive`, `color`, `colForeground`, `alias radius`)
- **`WChoiceButton.qml`**: `WButton` (`bool animateChoiceHighlight: true`)
- **`WMouseAreaButton.qml`**: `MouseArea` (`real radius`, `colBackground`, `colBackgroundHover`, `colBackgroundActive`, `colBorder`, `colBorderHover`, `color`, `borderColor`, `Item background`)
- **`WPanelIconButton.qml`**: `WButton` (`alias iconName`, `alias iconSize`, `alias monochrome`)
- **`WTextButton.qml`**: `WButton` (40px height, centered `WText`)
- **`WSessionScreenTextButton.qml`**: `WTextButton` (`bool keyboardDown`, `alias focusRingRadius`)
- **`PowerButton.qml`**: `WSessionScreenTextButton` (`var services: Looks.services`, `"power"` icon + Shut down / Restart `WMenu`)
- **`WFadeLoader.qml`**: `Loader` (`bool shown: true`, `alias fade`, `alias animation`)
- **`WListView.qml`**: `ListView` (`WScrollBar`, displaced transition)
- **`WScrollBar.qml`**: `ScrollBar` (`color color: Looks.colors.controlBg`)
- **`WMenu.qml`**: `Menu` (`bool downDirection: false`, `bool hasIcons: false`, `color color: Looks.colors.bg1Base`, `alias backgroundPane`, `real sourceEdgeMargin`)
- **`WMenuItem.qml`**: `MenuItem` (`colBackground*`, `colForeground*`, `color`, `fgColor`, `real inset: 2`)
- **`WProgressBar.qml`**: `ProgressBar` (`value`, smoothed Fluent track)
- **`WIndeterminateProgressBar.qml`**: `StyledIndeterminateProgressBar` (3px rounded pill)
- **`WSlider.qml`**: `Slider` (`real trackWidth: 4`, `string tooltipContent`, `bool scrollable: false`)
- **`WStackView.qml`**: `StackView` (`real moveDistance: 30`, `int pushDuration: 200`, `int fadeDuration: 80`, `list<real> bezierCurve`, `list<real> fadeBezierCurve`)
- **`WSwitch.qml`**: `Switch` (`real indicatorHeight: 12`, `real indicatorPressedHeight: 14`, `real indicatorPressedWidth: 17`, `color checkedColor`, `color uncheckedColor`, `color borderColor`)
- **`WText.qml`**: `Text` (Fluent UI font, `Looks.colors.fg`, `Looks.colors.link`)
- **`WTextWithFixedWidth.qml`**: `string longestText`, `alias text`, `alias font`, `alias horizontalAlignment`, `alias verticalAlignment`, `alias color`
- **`WTextInput.qml`**: `TextInput` (Fluent UI font, `Looks.colors.selection`)
- **`WTextField.qml`**: `TextField` (Fluent UI font & `Looks` background/border without `FluentWinUI3` module dependency)
- **`WToolbar.qml`**: `real padding: 9`, `alias colBackground`, `alias spacing`, `alias radius`, `default alias toolbarData`
- **`WToolbarButton.qml`**: `WButton` (`implicitHeight: 32`)
- **`WToolbarIconButton.qml`**: `WToolbarButton` (`icon.name`, square)
- **`WToolbarIconTabButton.qml`**: `TabButton` (`icon.name`, `icon.color`)
- **`WToolbarSeparator.qml`**: `Rectangle` (1x24 vertical divider)
- **`WToolbarTabBar.qml`**: `TabBar` (`currentIndex`, `count`, sliding indicator)
- **`WToolTipContent.qml`**: `required Item realContentItem`, `alias radius`, `real verticalPadding: 8`, `real horizontalPadding: 10`
- **`WToolTip.qml`**: `StyledToolTip` (`Item realContentItem`, `text`, `extraVisibleCondition`, `alternativeVisibleCondition`, `verticalPadding`, `horizontalPadding`)
- **`WPopupToolTip.qml`**: `PopupToolTip` (`Item realContentItem`, `real visualMargin: 11`, `text`, `extraVisibleCondition`, `alternativeVisibleCondition`, `anchorEdges`, `anchorGravity`, `updateAnchor()`)

## Common Widgets, Notification Helpers, Models & Quick Toggles

- **`Circle.qml`**: `Rectangle` (`double diameter`)
- **`StyledImage.qml`**: `Image` (`list<string> fallbacks`, `int currentFallbackIndex`, async opacity fade-in, DPR `sourceSize`)
- **`FadeLoader.qml`**: `Loader` (`bool shown: true`, `alias fade`, `alias animation`)
- **`FocusedScrollMouseArea.qml`**: `MouseArea` (`bool hovered`, `real moveThreshold: 20`; signals `scrollUp(int delta)`, `scrollDown(int delta)`, `movedAway()`)
- **`StyledListView.qml`**: `ListView` (`real removeOvershoot: 20`, `int dragIndex: -1`, `real dragDistance: 0`, `bool popin: true`, `bool animateAppearance: true`, `bool animateMovement: false`, `real scrollTargetY: 0`, `real touchpadScrollFactor: 100`, `real mouseScrollFactor: 50`, `real mouseScrollDeltaThreshold: 120`, `bool fasterTouchpadScroll: false`, `resetDrag()`)
- **`StyledFlickable.qml`**: `Flickable` (`real scrollTargetY: 0`, `real touchpadScrollFactor: 100`, `real mouseScrollFactor: 50`, `real mouseScrollDeltaThreshold: 120`, `bool fasterTouchpadScroll: false`)
- **`StyledScrollBar.qml`**: `ScrollBar` (used by `StyledListView` / `StyledFlickable`)
- **`StyledRectangularShadow.qml`**: `RectangularShadow` (`required var target`, `blur`, `offset`, `spread`, `color`, `cached`)
- **`StyledToolTipContent.qml`**: `required string text`, `bool shown: false`, `real horizontalPadding: 10`, `real verticalPadding: 5`, `alias font`, `bool isVisible`
- **`StyledToolTip.qml`**: `ToolTip` (`bool extraVisibleCondition: true`, `bool alternativeVisibleCondition: false`, `readonly bool internalVisibleCondition`)
- **`PopupToolTip.qml`**: `string text`, `bool extraVisibleCondition: true`, `bool alternativeVisibleCondition: false`, `real horizontalPadding: 10`, `real verticalPadding: 5`, `real horizontalMargin`, `real verticalMargin`, `var anchorEdges: Edges.Top`, `var anchorGravity`, `Item contentItem`, `updateAnchor()`
- **`StyledIndeterminateProgressBar.qml`**: `ProgressBar` (`indeterminate: true`, `color accentColor: Looks.colors.accent`, `color trackColor: "transparent"`)
- **`CalendarView.qml`** (+ **`WeekRow.qml`**): `Component delegate`, `int paddingWeeks: 2`, `var locale: Qt.locale()`, `int weeksPerScroll: 1`, `real targetWeekDiff: 0`, `real weekDiff`, `int contentWeekDiff`, `bool scrolling`, `date todayDate`, `date dateInFirstWeek`, `date focusedDate`, `int focusedMonth`, `real verticalPadding: 0`, `real buttonSize: 40`, `real buttonSpacing: 2`, `real buttonVerticalSpacing`, `scrollMonthsAndSnap(int x)`
- **`FullscreenPolkitWindow.qml`**: `Scope` (`required Component contentComponent`, `var services: Looks.services`, `bool active: services?.polkit?.active ?? false`)
- **`NotificationHeaderButton.qml`**: `WBorderlessButton` (`real implicitSize: 16`)
- **`WNotificationDismissAnim.qml`**: `SequentialAnimation` (`required var target`)
- **`WSingleNotification.qml`**: `MouseArea` (`required var notification`, `bool expanded`, `string groupExpandControlMessage`, `readonly bool isPopup`, `real dragDismissThreshold: 100`, `var services: Looks.services`, `var bus: Looks.bus`, `string screenName: ""`, `dismiss()`, signal `groupExpandToggle()`)
- **`IndexModel.qml`**: `ScriptModel` (`required int count`, `values: [0..count-1]`)
- **`LauncherSearchResult.qml`**: `QtObject` (`enum IconType { Material, Text, System, None }`, `enum FontType { Normal, Monospace }`, `type`, `fontType`, `name`, `rawValue`, `iconName`, `iconType`, `verb`, `blurImage`, `execute`, `actions`, `id`, `shown`, `comment`, `runInTerminal`, `genericName`, `keywords`, `category`)
- **`QuickToggleModel.qml`**: `QtObject` (`required string name`, `string statusText`, `string tooltipText`, `string icon`, `bool hasStatusText`, `bool available`, `bool toggled`, `required var mainAction`, `bool hasMenu`, `var altAction`, `default list<QtObject> data`)
- **Backed Quick Toggles** (each inherits `QuickToggleModel` with `var services: Looks.services`, `var bus: Looks.bus`, `string screenName: ""`):
  - `AudioToggle.qml`, `BluetoothToggle.qml`, `ColorPickerToggle.qml`, `DarkModeToggle.qml`, `GameModeToggle.qml`, `IdleInhibitorToggle.qml`, `MicToggle.qml`, `NetworkToggle.qml`, `NotificationToggle.qml`, `PowerProfilesToggle.qml`, `ScreenSnipToggle.qml`

## Connections (tray, quick settings, settings/pages/Network*, Bluetooth*)
Studied on real captures of Windows 11 (Wi-Fi and Bluetooth flyouts, Bluetooth & devices, "Edit IP settings") and the glyphs of its icon font:
- One tray icon says what is used: Wi-Fi bars, a monitor with a cable, a globe with a stop sign without a network, a plane. A cable wins over Wi-Fi.
- Tiles are two halves: left switches, right opens the list in the same panel. The label is the network or the device; off is grey.
- Only the network in use has a second line at rest ("Connected, secured"). An open row shows "Connect automatically" and Connect; then it asks for the key in the same place with Next and Cancel.
- Bluetooth lists paired devices first, then the others, with kind, state and battery; pairing shows its code in the row.
- Each reason for an empty list has its own sentence: `wifiProblemText`, `problemText` of the services.
Reused: the lists of end-4's waffle (GPL-3.0-only, adapted). Icons: `fluentui-system-icons` regular (MIT): `airplane`, `globe-prohibited`, `globe-warning`, `info`, `xbox-controller`, `headset`, `phone-laptop`, `smartwatch`, `print`, `cursor`, `inking-tool`. That set has no mouse (tried Mouse, Cursor, Mouse Scroll): the cursor stands for it; no monitor with a cable (tried Ethernet, Network Adapter, Desktop Flow): `ethernet` is Plug Connected; and no monitor with a warning: no internet over cable is the globe with one.

## Right-click menus: `WContextMenu.qml`

One menu for every part: rows in, `triggered(id)` out. `WMenuFlyout.qml` is one pane of it. Row format and use are in the head of each file.
What the real one is (dark capture of 23H2 at 100 %, light captures of 2025/26, WinUI's `MenuFlyout_themeresources.xaml`, MIT):
- Acrylic pane, 8 px corners, 1 px outline. Rows 32 px, hover plate 4 px inside with 4 px corners, separators from edge to edge (9 px step).
- Picture at 15 px, text at 42 px (Body 14), shortcuts Caption 12 in grey in one left-aligned column. As wide as its texts need.
- Pictures are thin lines in two colours: text colour and accent. Files: button row of five with the name below, 65 px each.
- Sub menu after 400 ms, level with its row, 7 px over the edge; check marks and dots stand in a column of their own.
- Opens from half its height in 250 ms (0,0,0,1), fades in 83 ms. No room below: opens upwards, with the button row at the bottom.
- Keys: arrows, Home/End, Enter, Escape one level back, right and left for sub menus, first letter.

Pictures: `icons/menu-icons.js`, path data of files-community/Files (`ThemedIcon`, made in this look), fluentui-system-icons and Phosphor (the brush), all MIT: `icons/LICENSE-MIT-menu-icons.txt`.
