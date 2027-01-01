# Task manager
Role `task-manager`. A window of its own (`qs -p modules/task-manager`, class `muda-task-manager`), so it opens and stays when the shell hangs. Closing it ends every process of it. Why our own and not a finished one: `docs/TASK-MANAGER.md`.

Opened by Ctrl+Shift+Esc, right click on Start, the Ctrl+Alt+Del screen and search ("Task Manager"). `./open [processes|performance|startup|services|settings]` shows the window that is already there, or starts one. Only without this module does the key open btop in a terminal.

## The real one (Windows 11 24H2)
- Title bar 48 px with search in the middle; rail 48 px, 240 px when open, rows of 40 px; command bar 48 px.
- Processes: column heads 52 px, rows 28 px, group heads 40 px; name 235, status 120, each number 73.5 px. Every number cell is tinted, stronger with more load. Apps first, then background processes; an app opens to show its windows and processes.
- Performance: list of 205 px with small graphs, large graph of 60 seconds with ten rows, numbers below it.
- Power usage: a word, very low to very high, no number. Ours is reckoned from processor and graphics time and is there only with a battery.
- End task stops an app at once. It asks for a system process.
- Sizes measured on captures of [Thurrott](https://www.thurrott.com/books/windows-11-field-guide/312232/task-manager-24h2) and [How-To Geek](https://www.howtogeek.com/834462/whats-new-in-the-task-manager-in-windows-11s-2022-update/).

## Parts
|File|What|
|---|---|
|`plugins/muda-core` (`task-monitor`)|Data, in Rust. Samples what the open page needs, nothing while minimized. Ends with the window|
|`Monitor.qml`|Rows, sorting, search, history, what is chosen, the question and the refusal: shared by the styles|
|`TaskList.qml`, `TaskRow.qml`|The process list and what a row of it knows and does; each style draws its row|
|`kit`|Window, colours and pictures of all our programs (`modules/twins/kit`). A face gets `model` (Monitor) and `look`|
|`windows/`, `nothing/`, `default/`|The three looks; `default` is made of the pieces of `modules/services/default` (`default/parts`), the field and the table of `windows` are those of `modules/services/windows` (`windows/parts`)|

## Safety
- End task: `SIGTERM`, then `SIGKILL` after three seconds. The start time is compared, so a reused process number is never hit.
- Session programs (Hyprland, the shell, sound, D-Bus, ...) and processes of other users are asked about first. There is no root helper: what belongs to root answers "Access is denied".
- Services the session needs are asked about before Stop and Restart.
- Startup apps: "Slows the start" comes from `modules/care/start.py`: under 0.3 s of the processor in the first half minute little, over 1 s much, as Windows counts it. Only `~/.config/autostart` is written. A system entry is switched off by a file of ours with `Hidden=true`, which goes away when it is switched on again.

## Icons
- `windows/icons/*.svg`: [microsoft/fluentui-system-icons](https://github.com/microsoft/fluentui-system-icons), MIT (`windows/icons/LICENSE-MIT.txt`).
- `windows/icons/program.svg`: `preferences-system-windows` (32 px) of [KDE Breeze icons](https://invent.kde.org/frameworks/breeze-icons) 6.31, LGPL-3.0-or-later. For programs without a picture, until the private import has the genuine one.
- App pictures and names come from the shell's list (`~/.cache/muda/app-icons.json`) and `modules/apps/styles`, the same as in the launcher and title bars.
- With the owner's own Segoe Fluent Icons in `~/.local/share/muda/private`, that font draws them instead. It is never in git.
- Fonts of nothing: `prototype/profiles/styles/nothing/fonts`.

## Limits
- Network per process counts TCP only. Disk and GPU per process are known for the user's own processes only.
- GPU load needs `gpu_busy_percent` (AMD).
- No Efficiency mode: lowering a priority cannot be taken back without root.
- No pages for App history, Users and Details.
