# Emoji panel (Windows)
The real one, from memory of Windows 11 (no capture in `upstream/win-ref`):
- About 360 x 420 at the text cursor; Wayland tells nobody where that is, so ours is above the taskbar, like the clipboard panel.
- On top the tabs (emoji, kaomoji, symbols; GIF and stickers need an online service and are left out), a search box, then a list in groups, and the groups again as icons at the bottom.
- A click writes and the panel stays; Enter writes the chosen one and closes; typing searches; arrows move; Escape closes.
- Names and search words are in the user's language when there is a file for it (en, es, pt), else English.

Data: Unicode emoji-test.txt and CLDR annotations (`shell/profiles/services/emoji`, Unicode-3.0), made by `tools/emoji-data`.
Pictures: Fluent UI System Icons (MIT). The emoji themselves are drawn by the emoji font of the system.
