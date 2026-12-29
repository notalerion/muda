# minimize-request

Hyprland plugin that turns application minimize button clicks into the Lua
`window.minimize` event.

## Behavior

Hyprland 0.57 receives client minimize requests (`xdg_toplevel.set_minimized` on
Wayland; `_NET_WM_STATE_HIDDEN` / `WM_CHANGE_STATE` on X11) and discards them.
This plugin listens to each window backend's `stateRequest` signal and emits the
same events as a `wlr-foreign-toplevel` bar: `minimized>>ADDRESS,1` on socket2
and `window.minimize(window, true)` in Lua, which `hypr/hyprland/minimize.lua`
handles.

Notes:
- Fullscreen windows are ignored so fullscreen X11 games do not minimize on
  focus loss.
- Only `minimized = true` requests are forwarded; restoration is handled by
  keybinds or the shell bar.
- Repeated requests from the same window within 500 ms are debounced.

## Build

```sh
cd plugins/minimize-request
make
```

This produces `minimize-request.so` in this directory (ignored by git).
`hypr/hyprland.lua` loads it on startup only if the `.so` exists.

To reload in a running session after rebuilding:

```sh
make reload
hyprctl plugin list
```

## After upgrading Hyprland

The shared library matches the exact Hyprland headers it was built against.
After upgrading Hyprland, rebuild with:

```sh
make clean && make
```
