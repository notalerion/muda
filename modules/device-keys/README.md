# Special keys
What a key of a keyboard does, for all or for one keyboard, and a layout for one keyboard alone.

- `actions.json`: what a key can do, and the usual keys. A new action = one line: `key` or `variable` for what a shortcut of the desktop does already, `event` for something of the shell. `locked` works on the lock screen, `here` stays with this computer while the keyboard serves another one.
- `keys.py`: puts the `keys` of the drivers (`modules/devices`), the user's own and the user's choices together, and writes the binds. See its head.
- `keys.lua`: makes the binds in Hyprland, at login and after each change; loaded by `hypr/hyprland/keybinds.lua`.
- `shell/profiles/services/deviceKeys.qml`: the service for the pages of the three styles.

No program stays running and nothing reads the keyboard: Hyprland's own binds do it, also per device. "Find a key" uses its empty submap for at most ten seconds.
Without this folder the shipped shortcuts work as before and the page is not offered. It has no `module.json`: there is nothing to apply or undo outside of it.

## Add keys of a keyboard
A line in `keys` of its `device.json` (docs/DEVICES.md), or "Find a key" on the page, which writes the user's own file:

    { "name": "M5", "code": "XF86Launch1", "action": "open.devices" }

- `code`: a key name, or `code:156`, the number of the kernel + 8. Both mean the same key. With Shift: `SHIFT + XF86Launch4`.
- `action`: an `id` of `actions.json`; without it the key is only listed. Never a command, so a file from somebody else cannot start anything.
- `on`: only this keyboard, by USB number (`0b05:19b6`). `by: "kernel"`: the kernel acts itself, it is shown and never bound. `event`: newer kernels do it themselves.

Choices are in `STATE/muda/device-keys.json`, by keyboard and key. Text to write is kept there in plain words.

Sources of the tables: systemd `60-keyboard.hwdb` and the Linux drivers hid-asus, asus-nb-wmi, ideapad-laptop, hp-wmi. Names and codes only.
