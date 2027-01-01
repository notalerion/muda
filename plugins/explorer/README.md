# Explorer look for Dolphin (windows style)
A Qt style on top of Breeze, loaded only by the `launch` and `open` of `modules/files`. Two keys: `muda-explorer` has the look of the file in `MUDA_FILES_LOOK`
(`modules/files/styles/STYLE/explorer.json`: `explorer` for all of Explorer, colours and sizes of menus, the bar of a disk, the name of the root disk); `muda-plain`, and a look that cannot be read, is
only This PC and names in the user's own Dolphin. One file for each part: `tree`, `home`, `pc`, `titlerow`, `search`, `address`, `pane`, `menu`, `preview`, `progress`; `window` puts them together, `style` is what Qt loads,
`look` and `words` are the values and names, `dolphin.hpp` every private name of Dolphin (docs/LTS.md: what is missing without it). Dolphin itself is not patched; classes are found by name, and a part that is not found is left as Dolphin has it. Without this file the module falls back to Breeze and `dolphin.qss`.

- Title row, measured on Explorer at 100 %: 40 px, tabs of 240 x 32 that stand on the row below (a second bar that mirrors Dolphin's, which is hidden), "+" opens Home, a free part to move the window, the three buttons of 46 x 30. The window says over Wayland that it draws its own frame, so hyprbars leaves it alone, and all of it works without any plugin of Hyprland
- Search box in the address row; Enter hands the words to Dolphin's own search
- Left pane: Home, Dolphin's Places, below them This PC with a tree that marks the open folder
- Home (`recentlyused:/files`): Quick access tiles above Dolphin's list of recent files
- This PC (`recentlyused:/locations`, whose list the page covers): folders, drives with free space, network places; from Dolphin's own model of places (Solid), so sticks and phones come and go by themselves. Eject, Bring the new photos over (a camera, a phone, or what has a folder DCIM, `modules/photos/open`), Format (only what can be taken out, `modules/disk-management/open-format`; also in the places at the side, in every style) and Properties on the right click
- Right click: short as in Windows 11, with a row of pictures; service menus (modules/filetools) under "File tools", all the rest under "Show more options". Sizes and colours as `WMenuFlyout.qml`
- The root disk is "Local Disk (C:)" or "System", never its label; the label on the disk stays
- Toolbars are loaded by the plugin (`MUDA_FILES_UI`); views and window size have folders of their own, so the user's own Dolphin keeps its settings
- Properties: the window of `modules/twins`, for files of this computer
- Space: shows the marked file (`modules/files/preview`, a process of its own in a sandbox); Space or Escape closes, the arrows go on. Without that program Space stays Dolphin's
- A copy, a move or a deletion that takes longer than half a second tells the bar how far it is (`com.canonical.Unity.LauncherEntry`), in every style; one that failed while another window was in use stays red until Files is in front again. Dolphin's own window for it stays
- Rows, column header and menus: quiet grey instead of accent blue

Names in Portuguese, Brazilian Portuguese, Spanish and English; in other languages Dolphin's own stay. Deleting, renaming and pasting are always Dolphin's own actions, with its questions and undo.
