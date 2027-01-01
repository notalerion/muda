# hyprbars

Optional title bar plugin for SSD windows (windows that do not draw their own
title bar) when the `windows` or `nothing` profile is active.

- **Upstream**: [`hyprwm/hyprland-plugins`](https://github.com/hyprwm/hyprland-plugins) (`hyprbars/`)
- **License**: BSD-3-Clause (Copyright (c) 2023, Hypr Development)
- **Pinned commit**: `2e03a09a92ba8b0adcd2840a69d84ffc2174b886` (verified for Hyprland `0.57.2`)

## Behavior

- `hypr/hyprland.lua` loads `build/plugins/hyprbars.so` only if the file exists
  and `_G.MUDA_PLUGINS ~= false`. It starts disabled (`plugin.hyprbars.enabled = false`)
  so `default` draws no title bars and reserves no space.
- `hypr/hyprland/titlebars.lua` enables `hyprbars` for a profile with a `frame` (`windows`,
  `nothing`) and adds Minimize, Maximize and Close. Each acts on its own window: `%w`
  in a command becomes that window's address.
- A window that draws its own bar gets none of ours. The plugin asks the window
  (xdg-decoration, KDE's decoration protocol, Motif hints), not a list of names;
  `hyprbars:no_bar` is there for the few that answer wrongly.
- What a bar looks like stands in `frame.bar` of `hypr/profiles/STYLE.lua`; the plugin knows no style.
- Switching back to `default` disables `hyprbars` and its CSD rule.
- **Without `build/plugins/hyprbars.so`**: the desktop and the `windows` profile
  start and run normally with zero errors; SSD windows simply have no title bar
  buttons.

## Our part, tied in by `patches/muda.patch`

|File|What|
|---|---|
|`fluent.cpp`, `fluent.hpp`|The bar: its look from the settings, buttons, icon, title, the corners under it|
|`pictures.cpp`|Signs, plates and icons, each made once and kept, at most 256 of a kind|
|`press.cpp`|Pointer: buttons, edges, dragging, what Lua is told|
|`frame.cpp`|Whether a client draws its own frame, and what it is told about it|
|`shadow.cpp`|The shadow|
|`start.cpp`|Our settings and Lua functions|

Upstream draws round buttons with a text character and one shadow for all. The
patch adds, only while `fluent = true`:

- flat buttons with thin glyphs, hover, pressed and unfocused colours; the
  mouse acts on release, over the same button; dialogs only get Close
- only the left button drags and presses; the right one runs `on_right_click`
  (the window menu: `hypr/hyprland/window_menu.lua`)
- the app's icon (`hl.plugin.hyprbars.set_icon(window, file)`)
- square content corners under the bar, and a two-layer shadow
- `hl.plugin.hyprbars.has_bar(window)`
- `hl.plugin.hyprbars.set_drag_hook(function(what, window))`: `"press"` when the mouse takes
  hold of the bar or the edge above it, `"release"` when it lets go. Binds never see these
  presses. Gone after a config reload, so set it again. The same function hears `"over"` when the
  pointer comes onto a maximize button, `"left"` when it goes and `"clear"` when the button is pressed

- `dot_glyphs`: the signs as a matrix of dots. The shapes are window-close,
  window-minimize and view-fullscreen of the dotware set (GPL-3.0, `modules/icons/CREDITS.md`)
  reduced to 5x5 dots; `buttons_on_hover` works with it

Look, in logical pixels: `button_width` (46), `button_margin` (0, to the edge), `button_plate` (0: the whole button, else
a disc of this size), `icon_size` (16, 0: none), `content_padding` (8), `title_drop` (0).

New options: `fluent`, `dot_glyphs`, `on_right_click`, `bar_color_inactive`, `col.text_inactive`,
`col.button_hover`, `col.close_hover`, `col.shadow`, `col.shadow_inactive`.

**Cost of keeping it**: our files are drawing, pressing and frame; `muda.patch` ties them into the
drawing and mouse code of `barDeco.cpp`. Every Hyprland update needs a
new pinned commit and probably a repaired patch. It reads private members of
Hyprland's two decoration protocols, which have no promise at all. If the patch does
not apply, the build stops and the old `.so` is not loaded by the new Hyprland. A
`.so` without the patch is ignored by the profile: no bars rather than round buttons.

Work on it in a copy of the sources, then copy our files back and write the patch again with
`git diff` without them. One patch, never a second one on top.

## Edges and pointer

All of it off unless the profile asks; only `windows` does.

- `edges = true`: the frame of a loose window is the window with its bar. Each edge and corner
  shows the right two-headed arrow and pulls in its own direction only (Hyprland takes the nearest
  corner, so the left edge also changed the height, and it shows no arrow above or beside the bar).
  Set `general:hover_icon_on_border = false` with it: then Hyprland does not draw a second one.
- `move_cursor = "left_ptr"`: the pointer while a window is moved, for every way of moving it.
- `own_frames = true`: a client that asks to draw its own frame is told that it does. Hyprland tells
  everybody "server side", and one that believes it (Zed) hides its buttons where we draw no bar.
  Every window without our bar also hears that minimize exists, when the plugin `minimize-request` is loaded (GTK 4
  draws the button dead otherwise).
  Off again, those clients hear "server side" as before.
- `hl.plugin.hyprbars.set_own_buttons(window, height)`: for a client that draws the three buttons
  itself and is not told of the pointer (kitty): the plugin lights them and keeps the arrow.

## Build

```sh
plugins/hyprbars/build.sh
```

This writes `build/plugins/hyprbars.so` without root. After upgrading Hyprland,
update the pinned commit in `plugins/hyprbars/build.sh` and re-run it.
