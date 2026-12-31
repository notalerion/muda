# Make a theme

Muda is two things. The **system** does the work: network, sound, screens, windows, notifications, updates, search,
settings, widgets. A **theme** only decides how all of it looks and where it stands. `default`, `nothing` and `windows`
are three themes on one system. A new one is made here, in the code: files with its name, next to those of the others.

The way below was walked once with a theme called `ember`, made from `windows`. Take the name you like: small letters,
digits, `-` and `_`.

## Setups: what is on a theme
A theme is how everything is drawn; a **setup** is what you put on it: widgets, wallpaper, colours, pointer and taskbar.
Each theme wears one setup, and whatever you change is kept in the one it wears. Settings > Styles (Themes, in the style
windows) makes, names, links and removes them; the editor of the desktop widgets switches among them. A part that is
switched off in a setup stays as it was when the setup is put on.

    qs ipc call setups list | next | wear NAME | create NAME

They live in `~/.config/muda/setups.json`; the code is `shell/profiles/services/setups.qml`.

## 1. Start small

`prototype/profiles/profiles/ember.json`

```json
{
  "name": "ember",
  "extends": "windows",
  "tokens": { "accent": "#ff7a1a" }
}
```

    tools/live/put && muda shell restart      puts your files in the installed release
    Settings > Personalization > Themes, or:
    qs -p ~/.local/share/muda/current/build/prefix/etc/xdg/quickshell/caelestia ipc call profile switchTo ember

That is a whole theme already. Everything you do not make comes from the one in `extends`. `default` is the plainest to
start from, `windows` and `nothing` have the most parts.

## 2. What a theme can have of its own

Make only what you want to be different. Copy the file of the theme you extend, give it your name, change it.

|What|File|
|-|-|
|Colours, dark or light, which parts|`prototype/profiles/profiles/ember.json`|
|A part of the screen: bar, start menu, lock ...|`prototype/profiles/slots/<part>/ember/`|
|What your parts share: buttons, letters, icons, colours|`prototype/profiles/styles/ember/`|
|**The Settings app**|`prototype/profiles/styles/ember/settings/`|
|Windows: borders, corners, gaps, blur, animations, title bar, keys|`hypr/profiles/ember.lua`|
|Terminal colours|`modules/terminal/kitty/themes/ember.conf`, and `ember-light.conf`|
|The line you type in|`modules/shell-prompt/zsh/prompts/ember.zsh`|
|**The picture and facts of a new terminal** (fastfetch)|`modules/fetch/configs/ember.json`, `modules/fetch/logos/ember.txt`|
|Names and icons of programs, which one opens for what|`modules/apps/styles/ember.json`|
|Icons, pointer, letters and colours of other programs (GTK, Qt), and under `terminal` the letters, edge and opacity in foot, Alacritty, WezTerm and Ghostty|`themes/profiles/ember.json`|
|The file manager|`modules/files/styles/`|

The terminal, the line and fastfetch fall back to `default`, not to the theme you extend: a theme made from `windows`
that should keep its terminal needs copies of those files.

## 3. A part of the screen

The parts: `bar` `launcher` `quickSettings` `notifications` `osd` `lock` `power` `taskView` `altTab` `snap` `polkit`
`screenshot` `recorder` `widgets` `wallpaper` `desktop` `clipboard` `run` `emoji` `layouts` `shortcuts` `magnifier` `project`.

From nothing: `bash prototype/profiles/new-part.sh bar ember`. From one that exists:

    cd prototype/profiles
    cp -r styles/windows styles/ember
    cp -r slots/bar/windows slots/bar/ember
    grep -rl styles/windows styles/ember slots/bar/ember | xargs sed -i 's#styles/windows#styles/ember#g'
    grep -rn '"windows"' styles/ember slots/bar/ember      # names inside the code: change those that mean the theme

and in `ember.json`

```json
"slots": { "bar": { "impl": "ember", "tokens": { "thickness": 60, "radius": 4, "showWidgets": true } } }
```

- A part with a new `impl` does **not** take over the `tokens` of the old one. Write down all you need.
- Do not leave a path to `styles/windows` behind: colours would come from two places and the bar stays blue.
- A part draws. It does not find out things by itself: everything is in `services` (`network`, `audio`, `apps`, `wm`,
  `media`, `system` ...). What a part gets and gives: `docs/SLOTS.md`.
- The lock screen only draws; the password stays with the system. If yours breaks, the built-in one comes.
- A part that fails to load is refused and the theme before stays on. The answer of `switchTo` says file and line.

## 4. The Settings app

`styles/<theme>/settings/Kit.qml` is the start: colours, letters, measures, icons, `accentColors`. Changing it alone gives
the same pages another face. Beside it:

|File|What|
|-|-|
|`WindowFrame.qml`, `NavPane.qml`, `nav/`|the window and its list of pages|
|`PageBase.qml`, `ToggleRow.qml`, `SelectRow.qml`, `SliderRow.qml` ...|the rows every page is made of|
|`pages/PageTable.qml`|which pages there are|
|`pages/*.qml`|the pages|

Copy `styles/windows` or `styles/nothing` as above. With no `settings/` of its own, a theme shows that of the theme it
extends; `default` shows the Settings of Caelestia. Settings come from the services, so a page of yours works the same
everywhere: `docs/SETTINGS.md`.

## 5. Terminal

- `ember.conf` is a normal kitty theme (`background`, `foreground`, `color0` to `color15`, `cursor`).
- `ember.zsh` needs one function, `_muda_prompt_render`, which sets `PROMPT` and `RPROMPT`. Ready to use:
  `$_MUDA_GIT_BRANCH`, `$_MUDA_LAST_STATUS`, `$_MUDA_LAST_DURATION`. If it changes anything else, `_muda_prompt_leave` puts it back.
- `configs/ember.json` is a normal fastfetch config; `__LOGO_DIR__/ember.txt` is your picture. A line with an `"id"` can
  be switched off or renamed in Settings.

## 6. Windows

`hypr/profiles/ember.lua` returns a table: `config`, `animations`, `layer_rules`, `window_rules`, `titlebar_height`, and the
functions `restyle`, `apply` and `undo`. The tables are put back when another theme comes; what `apply` does, `undo` undoes. `hypr/profiles/nothing.lua` is the shorter one to read.

## 7. Where names are still written in the code

A theme works without these. For one that shall be complete, look here:

|Where|What|
|-|-|
|`modules/widgets/engine/Look.qml`|widgets look like `windows` or `nothing` if the name contains it, else like `default`|
|`modules/files/apply.py`, `SUPPORTED_STYLES`|the file manager|
|`modules/task-manager/shell.qml`|the task manager takes the theme you extend|
|`modules/icons/apply.py`|drawing icons as dots belongs to `nothing`|
|`shell/modules/firststart/FirstStart.qml`|the three cards of the first start|

## 8. Before you share it

    bash prototype/profiles/check.sh | grep ember      nothing should come out (our own parts share some files and are named)
    qs ... ipc call profile status         what is on, and what went wrong

Change to `default` and back twice: nothing of yours may stay behind. Look at it light and dark, and on two screens.
Icons and letters only with a licence that lets you pass them on; put the licence beside them.
