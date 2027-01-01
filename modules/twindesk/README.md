# Shared desk with TwinDesk (`modules/twindesk`)

One provider of the role `shared-desk`: mouse, keyboard, copied text and pictures, files, and a phone, through
[TwinDesk](https://github.com/InukaAsith/TwinDesk) (GPL-3.0, normal edition). The other one is `modules/shared-input`
(lan-mouse). Only one of them is on at a time, and every computer needs the same one. Off until switched on.

## Build, update, remove

    modules/twindesk/build            # into build/twindesk/, nothing outside it (about 300 MB, plus 118 MB of downloads)
    modules/twindesk/build --remove   # that folder goes
    modules/twindesk/twindesk.py forget   # pairings, settings and the right to read mouse and keyboard go

`source.json` pins the commit and the checksums of Electron and `ws`. The build has no network while it compiles.
To update, change the commit there and build again. `patches/` is applied on top.

## What runs

A transient user unit, `muda-twindesk.service`; no unit file is written. `twindesk.py run` waits for the compositor and
then becomes TwinDesk, so no Python stays beside it (11 MB). When a session is over it gives up after a minute; the next one starts it. Pairings and settings are in
`~/.local/state/muda/twindesk`. It needs write access to `/dev/uinput` and read access to `/dev/input`; TwinDesk's own
Fix gives that to a copy of its helper, not to the account, and asks for the password. Settings > Shared desk has a button
that starts it (`twindesk.py access`). The right counts for that very file, so `build` keeps the helper from before while
its source is the same (`helper-stamp`); only a changed helper, or `build --force`, asks again. The button is ours because TwinDesk's window shows its Setup page only while `setup.done` is not set. Nothing runs on the login or lock screen.

Off: its updater, plugins, web access, terminal, sound, camera, Tailscale, logs to others. Its window can switch them on;
the next change in Settings > Shared desk switches off again what `wanted()` in `twindesk.py` lists.

## While nobody is there

TwinDesk is Electron, eight processes. So `twindesk.py run` first becomes `listen.py`, in the same unit: one small process that
says every 4 s "I am here" in TwinDesk's own words (beacon, UDP 47801) and answers who asks. It turns into TwinDesk when a paired
computer is heard, when somebody connects to TCP 47800, or when a computer that is not paired has just started TwinDesk: it may want to
pair. Our own page, which keeps it running as long as it is open, and the button for the window wake it by such a connection. Two that only listen wake each other.

With TwinDesk a timer starts, `muda-twindesk-rest`: every 5 minutes `twindesk.py rest` looks whether a computer is connected, a window
of TwinDesk is open, or our page was open in that time. When two looks in a row find nobody, it listens 12 s for a paired one, and then
`listen.py` takes its place again. One look is not enough: the network may be gone for a moment, with a file on its way.
No listening with the phone switched on (it comes over Bluetooth) and before TwinDesk's first start, which makes this computer's key.
Its sign in the tray is there only while it runs. If a computer that is not paired was running TwinDesk all along and asks to pair
while we listen, its first try says "No TwinDesk" and wakes us; the second one works.

## Settings

Settings > Shared desk has the switches and the arrangement: every screen of every computer in its real size, moved with
TwinDesk's own `move` (`twindesk.py move ID X Y`), and a paired computer that is gone can be removed (`remove ID`). Pairing has no way in from outside, so the page opens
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
`docs/old/twindesk-hyprland-730.txt`.

## Trying it

`tools/nested/session modules/twindesk/tests/desk/two pair keys copy file kill rest cross` runs two computers on one
private network with fake devices. Never start it in a real session: a real `/dev/uinput` belongs to the whole computer.

## `patches/no-thunar-entry.patch`

TwinDesk adds "Send to" to `~/.config/Thunar/uca.xml`, the user's file, and leaves it there. Here it writes that into its
own folder, like its entries for the other file managers.

## `patches/off-is-off.patch`, `patches/no-autostart.patch`

What Settings > Shared desk has off (`MUDA_OFF`) has no switch in TwinDesk: its page is gone from the window, and no
message and no saved pair finds one to turn on. The same holds for what that page does not offer: notices, sound,
programs, terminal, sharing the screen from the other side. What is on has its page there for the finer choice (only send, only from
one computer); `apply` leaves that alone until the switch in Settings goes off and on. `off` in `desk.js` shows it.
"Open at login" in its window has no effect, because Muda starts it.

## `patches/push-to-cross.patch`

The strip that catches a dragged file was an XWayland window. Hyprland makes one of 2 px 640x400, and at the edge the bar
lies above every window. It is a layer now (`layerstrip.c`; `layer-shell.*` and `xdg-output.*` are made by wayland-scanner
from wlr-protocols and wayland-protocols). TwinDesk showed it at every press of the button, and a file that touched it was
gone to the other computer. Now it is there only near the edge once the hand has moved, and the file crosses with the push the pointer alone needs. With several devices nobody heard the button come up after a file was
dragged home, so it never landed ("in, cancelled"); now it does. The folder under the pointer is asked of Hyprland.

"couldn't fetch it" in the log is harmless: the fast way asks for a random port, which a firewall refuses, and the same
file goes over port 47800 at once.

## `patches/real-map.patch`

`/v1/layout` knew only cells, which count no more once there is a map by pixels. It now tells the map and where every edge
leads, and takes `{move: {id, x, y, snap}}` and `{forget: ID}`. The displays a computer tells the others have their size in
mm, asked of Hyprland (`linux/mmsizes.js`); a computer without this patch does not send it and is drawn by pixels. Its own
map draws with `shell/pieces/RealSize.js`, which `build` copies: the same file our pages use. Positions stay in pixels.

## `patches/window-goes.patch`

With several computers TwinDesk made its window hidden at the start and only hid it on closing. Now it is made when it is
opened and goes when it is closed, as TwinDesk itself does it for one computer (`linux/main.js`). Lab, one computer:
hidden 289 > 209 MB, after closing 293 > 232 MB. What stays is Electron itself.

## Measured

Two sandboxed computers on one busy machine, 15 s each; CPU is a share of one core. At rest 3.5–6.7 % and about 200
wakeups a second, 264–280 MB; in two runs the receiving computer used 28 % and 419–449 MB (measured shortly after a
file arrived; why is not known). Mouse moving on the other computer: 13–18 % on each side. The remote debugging door of
the test was open meanwhile.
