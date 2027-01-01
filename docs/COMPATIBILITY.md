# Compatibility: what a program may expect from the desktop
States: **ok** = tested here, **read** = the parts are there, by reading only, **fixed** = was missing, **open** = known fault, **unknown** = nobody looked.
|What|State|How it works, what is left|
|---|---|---|
|Program icons|fixed|One lookup, `shell/profiles/services/AppIcons.qml` asks a list that `plugins/muda-core` (`icons.rs`) writes: theme of the style, its parents, breeze, Papirus, Adwaita, hicolor, pixmaps, Flatpak and Snap folders, then any other installed theme, then a neutral picture. All 146 programs of the test machine have one.|
|Icon a window brings itself|open|Only for programs without a `.desktop` file. Hyprland does not pass it on|
|Window to program|fixed|By id, `StartupWMClass`, last part of the id, program file, name. Steam games by number, web apps of Chromium browsers by class. Tested with made-up entries; Wine, Java and Electron programs unknown|
|New program while running|ok|Its icon is there about 4 s after the installation|
|Tray|ok|StatusNotifier. Icons with a folder or picture of their own stay as sent|
|Tray of old X11 programs|open|`xembedsniproxy` of Plasma works under Hyprland (tried), but its helper window shows as a black square and as a taskbar button. Not started until that is hidden|
|"Open with" in KDE programs|fixed|`XDG_MENU_PREFIX` is set to the menu file that is installed (`hypr/hyprland/env.lua`). In a session: unknown|
|Programs that start at login|fixed|`~/.config/autostart` and `/etc/xdg/autostart` through systemd, after the shell (`bin/muda`, `login_apps`). Tested with a stand-in for systemd. In a real login: unknown|
|Password prompt (polkit)|fixed|An agent of the system used to start first, so the prompt of the style could never show. Now the shell runs exactly one. Test: `tests/offscreen/polkit-agent`. With a real password: unknown|
|File chooser|read|`xdg-desktop-portal` with our own (`plugins/file-dialog`), else the one of `gtk`|
|Dark mode, links|read|`xdg-desktop-portal` with the `gtk` portal, chosen by the `hyprland-portals.conf` that Hyprland's portal brings. `muda doctor` names what is not installed|
|Screen sharing (Discord, OBS, browsers)|read|`xdg-desktop-portal-hyprland` and PipeWire. Never tried here|
|Default programs|read|`mimeapps.list` of the user, which we do not change without asking|
|Passwords of programs (keyring)|read|`gnome-keyring` starts with the session. Unlocking it at login depends on the PAM files of the login screen|
|Look of GTK 3/4 and Qt 5/6|read|`themes/apply.py`. Flatpak programs too, by `themes/flatpak.py`; those of Qt drawn by Breeze in our colours|
|X11 programs on a scaled screen|read|Sharp by themselves (`draw_x11` in `hypr/hyprland/displays.lua`): `force_zero_scaling`, and `Xft.dpi` by `xrdb` says how large. The main screen decides for all. Qt grows whole, GTK only its letters, Wine and plain Java stay small: Settings, Display, "Enlarged". Nothing changes at 100 %. Never seen here|
|Input methods (fcitx, ibus)|unknown||
|Drag and drop between programs|unknown||
|Games in fullscreen|read|Tagged by class (`hypr/hyprland/rules.lua`); tearing is off|
