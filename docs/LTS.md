# Long-term support

Goal: install it once. Neither a system update nor our own update leaves the desktop broken.

## What can break us
| Piece | What breaks it | How we notice | Without it |
|---|---|---|---|
| Hyprland config (`hypr/`, Lua) | The Lua interface changes | The sandbox check before an update; at login the start file catches the error | Rescue mode: a message, a terminal key and an exit key |
| Quickshell | Built for another Qt; its interface changes | `qs --version` differs or fails | Hyprland with all its keys, no bar; a terminal opens with `muda doctor` |
| Qt | A new minor version. Our `i18n`, `scheme` and `multimedia` libraries use Qt's private interface, which has no promise at all. `multimedia` reads the stored wallpaper through it (`storedpicture.cpp`), because the public way keeps 6 MB of file in memory; without it `lookupSync` alone gives the file to Qt | Version differs from the one in the build | The shell is tried; if it dies, an older release is tried, then as above |
| Caelestia plugin (C++) | Qt, or any library it links with gets a new major version | `ldd` finds a missing library | As above; the shell cannot start without it |
| `minimize-request` plugin | Any other Hyprland build | Hyprland's ABI text differs from the one in the build | Not loaded. Minimize works from keys and bars, not from an application's own button, and a window is away and back at once, without its way to the bar |
| `dynamic-cursors` plugin | Same; pinned to one Hyprland version. `idle.patch`: without it 65 wakeups a second at rest instead of 2.9, no setting stops its timer. `theme.patch`: without it a new pointer theme shows only after the shape changes, and a theme without lines gets the pictures of another one | Same | Not loaded. The pointer does not grow when shaken |
| TwinDesk (`modules/twindesk`), six patches, looked at again on its newest source on 2026-12-31: `hyprland-pointer` (its #730, still open: the pointer leaves in the middle of the screen), `no-firewall-prompt` (firewall-cmd asks for a password, three unanswered ones lock the account), `off-is-off` (the other computer could switch files on here), `no-thunar-entry` and `no-autostart` (it writes in the user's own files; `XDG_CONFIG_HOME` would also hide the browser and mouse settings it reads there), `real-map` (the arrangement in Settings) | A new version of it; the commit is pinned | The build stops at the patch that does not apply | Shared desk through `modules/shared-input` |
| `explorer` plugin (Qt style for Dolphin) | Qt or a KDE library gets a new major version; Dolphin renames its classes | Qt does not load it; a class is not found by name | Dolphin starts with Breeze and our `dolphin.qss`; a part not found stays as Dolphin has it. The names stand once, in `plugins/explorer/dolphin.hpp`. Gone: `DolphinMainWindow` everything of ours but colours and menus; `tabWidget` our tabs, and This PC, Home and the search have no page to stand on; `placesDock` our pane; `mainToolBar` tabs and search box; `commandBar`, `toggle_search` the box or its search; `DolphinViewContainer` This PC, Home and the search; `Search::Bar` the words are not handed over; `KItemListContainer` the quiet rows, Open in the menu and Space; `DolphinView` Space; `DolphinContextMenu` the short menu; `DolphinRemoveAction` the picture for deleting for good; `KUrlNavigatorButton` the neutral name of the disk in the path; `urlChanged` our pages do not follow; `tabCountChanged` tabs follow at the next change; `changeUrl`, `openNewTabAndActivate` a click in our parts does nothing |
| "Open file" of other programs (`plugins/file-dialog`): KFileWidget of kio, read against 6.33; the backend interface of xdg-desktop-portal, read against 1.22.2 | A KDE library gets a new major version; the interface FileChooser changes | The window does not start or shows nothing within 2 s | The dialog of `xdg-desktop-portal-gtk`, by itself. Not built: `muda.portal` is not found and gtk is asked at once |
| Space in Files (`plugins/explorer`, `modules/files/preview`) follows the signal `selectionChanged(KFileItemList)` of `DolphinView`, by name, and asks the window with a `ShortcutOverride` whether Space belongs to a typed search. Seen with Dolphin 26.12.0 | Dolphin renames the signal or the class | `connect` says no | Space does what Dolphin does with it. Known: the viewer has no network, no D-Bus and writes nothing, but it holds the sockets of Wayland and PipeWire, so a decoder that was broken into could see the screen or hear the microphone |
| `hyprbars` plugin (BSD-3-Clause) with our drawing beside it (`fluent.hpp` and five parts), tied in by one patch. No setting of Hyprland or hyprbars draws flat buttons, the icon, two shadows, arrows at the edges of the bar, or tells Lua of a drag of the bar | Same; pinned to one commit. It also reads private members of two decoration protocols | Same | Not loaded. Windows that draw no title bar have no buttons; keys still minimize, maximize and close |
| Title row of the terminal (`modules/terminal/kitty/windows_tabs.py`, windows only) | kitty renames what is private to it: `TabBar`, `TabManager`, `set_tab_bar_render_data`. Needed because no setting of kitty can put tabs, + and window buttons in one row. Written for 0.50 | An error in kitty's own log that starts with `muda:` | kitty's own tab bar, and the title bar of the desktop comes back (tag `muda-own-frame` is taken off) |
| Caelestia command (`caelestia`) | Not part of this repository | `muda doctor` | Screenshot, recording, clipboard and emoji keys do nothing |

Every new compositor plugin or private interface gets a row here, with its reason. Reasons today: Hyprland drops minimize requests from applications and cannot shrink a window into a button (`minimize-request`, with the fading picture Hyprland itself uses for closing, `IFadeout`), has no shake-to-find (`dynamic-cursors`), and draws no title bar buttons (`hyprbars`).
A plugin must be loaded on every pass of the config, with no "is it loaded" guard: with a guard Hyprland unloads and reloads it for ever and the login hangs. `tests/lts/login` checks it.

## Safe loading
`bin/muda` marks a start in `~/.local/state/muda/starting` and takes the mark away when the shell has been up for 20 s. A sign-out or shutdown in order takes it away too, whenever it comes; only when it is older than 25 s and no shell lives (it died, or never came) it stays. Still there at the next login (a crash, a power cut): the first time that start is a normal one again (`missed`), the second time in a row it goes with less, and a notification says so with "Try again with everything". Each failure is one step further: 1 without compositor plugins and the user's own modules and styles; 2 the default style without modules; 3 only `shell/rescue`, a bar of plain Quickshell with a terminal, retry, `muda rollback` and log out. After a start that held for 20 s with less, the next login tries everything by itself, once. If that fails too, the step stays until `muda shell retry` or another release; a session with everything that ended in order allows a new try. After an update that was cut off and mended (`/var/lib/muda-update/mended`) the next login tries everything too. In step 3 Muda looks for its own update at each start, unless that is switched off.
The installed shell loads its QML by path, from the links in `lib/qt6/qml-local` (`tools/build/local-qml.py`), which halves the time until the bar shows. If that does not load it ends with an error at once, and `bin/muda` starts the same release the way Quickshell finds the files itself, then without the style, then an older release.
A shell that ends by itself starts again; the fourth time within a minute is a failure too. With the session of the image, Hyprland that ends by itself comes back as Muda, first without plugins, then a step further each time within ten minutes, and the fifth time the login screen comes (`os/system/usr/local/lib/muda/hyprland`). A release that never ran well for 20 s goes back by itself to the last one that did (`~/.local/state/muda/good`). Super+Shift+Escape (bound first in `hypr/hyprland.lua`, needs no shell) goes one step safer at once. `muda doctor` shows the step and why.

## To try once in the real session
The sandbox has made-up passwords, no sleep and no real recorder hardware. After the first login with Muda, once, with a text console (Ctrl+Alt+F3) signed in beside it, so that a broken lock locks nobody out. With `tools/live` on another desktop the lock of Muda is off and Windows+L stays that desktop's own: nothing to try there.
1. Windows+L: every screen locks; a wrong password is refused, the right one opens. Again with Caps Lock on, and with a second keyboard layout.
2. Ctrl+Shift+Escape while locked: Caelestia's own lock takes over and opens with the same password.
3. On the text console `muda shell stop` while locked: the session stays closed. The key for it (`kbRestoreLock` in `hypr/variables.lua`) brings the lock back, and the password opens it.
4. Sleep and lid: locked before the picture comes back, on every screen. Again with a screen plugged in or out while asleep.
5. The battery limit after waking, a program that asks for the administrator password, and a recording of a screen with sound.

## Supported versions
Tested: Hyprland 0.57.2, Quickshell 0.3.2 (`9b0f339`), Qt 6.12.0. Qt older than 6.10 does not build.
Newer versions are not refused: they count as supported on a machine once the build passes the sandbox checks there.

## How it is kept working
- Each release is a folder of its own, `~/.local/share/muda/releases/<commit>-<system>`: source, build and plugins. `current` points at one. The second half of the name stands for the versions of Hyprland, Qt and Quickshell it was built for, so the same commit can exist twice.
- An update is built in a new folder and must pass `tools/check-all --release` in the sandbox. Only then does `current` move, in one step. A failed update changes nothing. Measured once from nothing on 2026-12-29: 9 min on a busy 36-thread machine, 91 MB installed; building needs about 6 GB for a while.
- A running session keeps the release it started with. The new one is used at the next login.
- At login the shell starts the programs of the autostart folders through `graphical-session.target`. systemd then also starts every service the user has enabled for that target, so the bar or idle program of an older desktop can come back: disable it with `systemctl --user disable NAME`.
- `current` and the two releases before it are kept. `muda rollback` goes back one.
- At login, if Hyprland's ABI changed, no compositor plugin is loaded: a wrong one could take the whole session down. The shell is a separate program, so it is tried first and replaced only if it dies. In both cases a message says so, and the rebuild runs in the background for the next login.
- An update compiles only the parts whose own folder, `tools/build`, `build/built-for` or compiler changed (`take_part` in `bin/muda.d/parts.sh`). The others are copied from a finished release beside it, each file against its checksum in `build/parts`, and a library that is not found makes it compile. Libraries find each other by `$ORIGIN`, so the release they came from can go. A plugin that reads a file outside its own folder must name it in `made_of`. `muda rebuild whole` compiles everything. `MUDA_PARTS=DIR`: a folder of releases from outside, such as the ones of an earlier trial or of the computer a virtual machine runs on, only read; the same key decides, so another Qt, Hyprland or compiler there compiles as ever.

## Installed with the system (os/iso)
- The image has one release for all users in `/usr/lib/muda`, made by `muda build-system`. It belongs to root; each user has links to it in `~/.local/share/muda` and builds updates there. Cleaning up removes the link, never the release.
- `/usr/lib/muda/current` is also the copy that root runs. An update asked for with a password renews it first (`muda renew --root`): root fetches the commit of the user's release from the published repository, puts its source beside the release of the image and moves `current` in one step. The parts outside it (hooks of pacman, `muda-kernels`, `muda-low`, the start generator) are renewed only then; a start only puts what is missing.
- What asks for the administrator's password (updates, store, accounts, private networks) starts only from that copy. Where a user installed Muda, it is made once with `muda root-copy [stable|dev]`: root gets the published branch itself and marks the folder with `helpers-only`, so nothing of the system around it is changed. Without the copy these parts say so and do nothing; `muda update` for the desktop goes on without it. The same command replaces a copy that is too old to renew itself, and chooses its channel.
- An update never goes down. Newer is a commit that contains the installed one and has no lower version, or, where neither contains the other (a repository made anew), one whose file `version` has the higher number. So each release raises that file; without one, or with one that is not `1.2.3`, a foreign history is refused. Both the user's part and root's ask `newer` in `bin/muda`.
- Given up by that: whoever holds the confirmed home can put a history there that lacks what is installed, if its number is higher; before, they had to build on ours. Home, https, checksums and signers are asked as before.
- A commit that differs from the installed one only in `README.md`, `pictures/` or `docs/` is no update: nothing is built or announced, and the next one is measured against what is installed. So nothing that runs may read these three. A diff that fails counts as an update.
- No `vgem` there, so an update is built but not tried in the sandbox. What does not start is caught at login, by safe loading and the release before it.
- What the installation could not do without internet is done by `muda-finish.service` (`modules/updates/system/muda-finish`) when a network comes up.

## Beside another desktop
`muda install --beside` leaves `~/.config/hypr` alone. Hyprland is started with `~/.local/share/muda/start.lua`, and "Muda" becomes a choice of the login screen with one command as root, which install prints. Its own files for Hyprland, such as `machine.local.lua`, go in `~/.config/muda/hypr`. The look of GTK and Qt programs is shared by both desktops, so it stays as it is until `~/.config/muda/app-themes` exists.

A computer whose own desktop needs another Quickshell (such as noctalia-qs) keeps it: put the original one in `~/.local/share/muda/quickshell/bin` (`quickshell`, and `qs` as a link to it), with libraries the system lacks in `../lib`. Muda and its sandbox then use that one, nothing else does. It is yours to replace when Qt changes; `muda doctor` tells when it no longer runs.

## Outside our own folders
Only two places, shown first and changed only with `--yes`:
- `~/.config/hypr`: what is there is moved whole to `~/.config/hypr.before-muda`, and a folder with one small start file takes its place. `uninstall` moves it back.
- Modules that are on may have written in the user's files, such as `~/.zshrc`. `uninstall` first turns each one off through the engine. If one cannot be undone it stops before removing anything.
- `~/.local/bin/muda`: a link to the command.

No packages, no root, no services: `vgem` (see Checks) is for the owner to switch on. Login screens stay a manual step (`login/README.md`).

## Channels
- `stable`: branch `stable`, what is installed without asking for more. A state of `main` that was built, checked and used on a real PC, then only fixes.
- `dev`: branch `main`.
- The copy for root (`/usr/lib/muda`) has a channel of its own, `/usr/lib/muda/channel`, which only root writes; without that file it is `stable`. What the user chose for the desktop does not change it.

## Off until proven
- `shell/plugin/src/Caelestia/qtonce.cpp` changes two addresses inside Qt (about 20 ms less for each new window). Only with `MUDA_FAST_QT=1`. On only after `tools/smooth` shows the gain on real cards, and off again if one crash points to it.

## Promises
- Slot contract, profile JSON and settings keys: add, never rename or remove. A stored format that must change carries a version, and is migrated with a backup. An older release must still start with the newer file, or rollback is a lie.
- The start file in `~/.config/hypr` and the commands `muda session` and `muda shell` keep working together across releases.

## Checks
The sandbox never uses the real graphics card: a fault there reaches the running desktop. It needs the kernel module `vgem`, loaded at boot, which root sets up once (`muda doctor` prints the command). Without it `install`, `update` and the rebuild at login stop before building and change nothing.

`tools/check-all` runs everything, `--fast` leaves out the sandbox, `--release` is what an update must pass.

Before a push to the public repository: `tools/names REPO`, on the computer that has the private list. It is a step of publishing; no installed computer has that list, so no update asks for it.
