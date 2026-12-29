# Explorer look for Dolphin (windows style)
A Qt style on top of Breeze, loaded only by the `launch` of `modules/files`. Dolphin itself is not patched; classes are found by name, and a part that is not found is left as Dolphin has it. Without this file the module falls back to Breeze and `dolphin.qss`.

- Tabs on top (a second bar that mirrors Dolphin's, which is hidden), "+" opens Home
- Search box in the address row; Enter hands the words to Dolphin's own search
- Left pane: Home, Dolphin's Places, below them This PC with a tree that marks the open folder
- Home (`recentlyused:/files`): Quick access tiles above Dolphin's list of recent files
- Right click: row of pictures on top, Open first, Windows names
- Properties: the window of `modules/twins`, for files of this computer
- Rows, column header and menus: quiet grey instead of accent blue

Names in Portuguese, Brazilian Portuguese, Spanish and English; in other languages Dolphin's own stay. Deleting, renaming and pasting are always Dolphin's own actions, with its questions and undo.
