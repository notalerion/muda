# Clipboard history (Windows)
The real one, from memory of Windows 11 (no capture in `upstream/win-ref`):
- A panel of about 360 px that comes up at the text cursor, else above the taskbar. Wayland tells nobody where the text cursor is, so ours is always in the middle above the taskbar.
- Title "Clipboard" and "Clear all"; one card per copy, newest first, up to five lines of text or the picture. On the right of the card "..." (Paste as text, Delete) and the pin.
- A click or Enter closes the panel and pastes; with Shift only the words, without colour and size. Up, Down, Delete and Escape work.
- Clear all leaves the pinned ones; pinned ones survive a restart, the rest does not.
- Off or empty it says so; off it has a button Turn on.
- Not taken: the tabs for emoji, GIF and symbols (nobody asked).

Engine: `services.clipboard` over cliphist (GPL-3.0). `delete.svg`, `hotspot.svg`: Fluent UI System Icons (MIT).
