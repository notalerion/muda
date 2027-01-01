# "Open file", "Save as", "Open with" and "May this program ...?" of other programs
The file dialog of KDE (`KFileWidget`, the one Dolphin's library brings) for every program that asks xdg-desktop-portal, in the look of Files.

- `muda-file-portal` (`portal.cpp`): has the name on the bus, takes the question, starts the window with `modules/files/launch`. A window that does not start, dies or shows nothing within 2 s: the portal of gtk gets the same question. Ends one second after its last answer
- `muda-file-dialog` (`dialog.cpp`): one window, one question, then it ends
- "Open with" (AppChooser) and "May this program use the camera?" (Access) are asked by the shell: one connection to `$XDG_RUNTIME_DIR/muda-asks.sock` for each question (`shell/profiles/services/asks.qml`, part `ask`). No shell, an end without an answer or nothing in sight within 2 s: gtk. If gtk cannot either: an error, never a No that would be kept
- `share/`: `muda.portal` and a `hyprland-portals.conf` that names these three only. `hypr/hyprland/env.lua` puts the folder into `XDG_DATA_DIRS` when the program was built; a file of the user in `~/.config/xdg-desktop-portal` or `/etc/xdg` comes before it
- `register`: tells D-Bus at the sign-in, in the runtime folder, which is gone at the sign-out

Off for one person: `~/.config/xdg-desktop-portal/hyprland-portals.conf` with `[preferred]` and `default=hyprland;gtk`.
