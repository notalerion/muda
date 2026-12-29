# Shared desk with TwinDesk (`modules/twindesk`)

One provider of the role `shared-desk`: mouse, keyboard, copied text and pictures, files, and a phone, through
[TwinDesk](https://github.com/InukaAsith/TwinDesk) (GPL-3.0, normal edition). The other one is `modules/shared-input`
(lan-mouse). Only one of them is on at a time, and every computer needs the same one. Off until switched on.

## Build, update, remove

    modules/twindesk/build            # into build/twindesk/, nothing outside it (about 300 MB, plus 118 MB of downloads)
    modules/twindesk/build --remove   # that folder goes
    modules/twindesk/twindesk.py forget   # pairings and settings go

`source.json` pins the commit and the checksums of Electron and `ws`. The build has no network while it compiles.
To update, change the commit there and build again. `patches/` is applied on top.

## What runs

A transient user unit, `muda-twindesk.service`; no unit file is written. Pairings and settings are in
`~/.local/state/muda/twindesk`. It needs write access to `/dev/uinput` and read access to `/dev/input`; TwinDesk's window
has a page for that (Setup, Input access). Nothing runs on the login or lock screen.

Off: its updater, plugins, web access, terminal, sound, camera, Tailscale, logs to others. Its window can switch them on;
the next change in Settings > Shared desk switches off again what `wanted()` in `twindesk.py` lists.

## Settings

Settings > Shared desk has the switches and the arrangement. Pairing has no way in from outside, so the page opens
TwinDesk's window for it; both computers show the same number. Files: Ctrl+Alt+C copies, Ctrl+Alt+V pastes on the
computer where the pointer is. They go to the program in front, or to Downloads.

## Network

Seen on the cable of two sandboxed computers, from start to pairing and use:

- UDP broadcast on port 47801: how computers find each other. It carries the computer's name.
- TCP 47800 between paired computers (TLS, certificates pinned at pairing).
- `redirector.gvt1.com`: Chromium wanted spelling dictionaries at every start. Blocked with `--host-rules`; it no longer shows up.

The update button in its window asks GitHub, only when pressed. That was read in the code, not tried.

## `patches/hyprland-pointer.patch`

Keeps the pointer from leaving in the middle of the screen on Hyprland (TwinDesk's #730). See
`docs/twindesk-hyprland-730.txt`.

## Trying it

`tools/nested/session modules/twindesk/tests/desk/two pair keys copy file kill rest cross` runs two computers on one
private network with fake devices. Never start it in a real session: a real `/dev/uinput` belongs to the whole computer.

## `patches/no-thunar-entry.patch`

TwinDesk adds "Send to" to `~/.config/Thunar/uca.xml`, the user's file, and leaves it there. Here it writes that into its
own folder, like its entries for the other file managers.

## `patches/off-is-off.patch`, `patches/no-autostart.patch`

TwinDesk keeps its switches per pair and takes changes from the other computer. What Settings > Shared desk has off
(`MUDA_OFF`) is left out of that: no message and no saved pair switches it on. The `off` test of `desk.js` shows it.
"Open at login" in its window has no effect, because Muda starts it.

## Measured

Two sandboxed computers on one busy machine, 15 s each; CPU is a share of one core. At rest 3.5–6.7 % and about 200
wakeups a second, 264–280 MB; in two runs the receiving computer used 28 % and 419–449 MB (measured shortly after a
file arrived; why is not known). Mouse moving on the other computer: 13–18 % on each side. The remote debugging door of
the test was open meanwhile.
