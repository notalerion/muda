# Programs of Windows 11
Calculator, Notepad and Properties, for the windows style. Each is one
Quickshell window; the shell need not run. `open NAME [FILES]` starts one or hands the files to
the one that runs. `modules/apps` writes their entries for the menu and makes them the default
for their files, below anything the user chose. Another style does not list them.

- `kit/`: window with title row, buttons, menus, questions, icons. Colours come from the look in use.
- `calculator/`: Standard, Scientific, Programmer, Date and twelve converters, on decimal numbers.
  `kinds.js` says which kinds and keys there are, `engine.js` works without a picture, `KeyGrid.qml` draws any list of keys.
- `calculator/Rates.qml`: Currency, with the daily rates of the European Central Bank. The only thing here
  that uses the network: one plain request to www.ecb.europa.eu, only when the page is open and the kept
  rates (`~/.cache/muda/rates.json`) are older than a day, or by "Update rates". Nothing about the user is sent.
- `calculator/graph.js`, `Graph.qml`: Graphing, up to five curves of y = f(x) in radians; own parser, no `eval`.
- `notepad/drafts.py`: a second after the last key an unsaved text is kept in `~/.local/state/muda/notepad`, and comes back at the next start until it is saved or not wanted.
- `notepad/print.py`: Print through the dialog of GTK 4 (`python-gobject`, optional; without it Notepad says so).
- `notepad/`: tabs, find and replace, encodings. `textfile.py` writes beside the file and swaps, keeps
  rights and links, notices a change on disk, and refuses letters the encoding does not have.
  Hard spaces stay (the text is read through a selection; `TextArea.text` loses them), and lines keep
  the line ends they have on disk. A text that did not arrive whole is not written.
- `properties.qml`, `properties/`: Properties of files, folders, drives, several files and apps (`open properties
  PATHS` or `app:ID.desktop`). `facts.py` reads and changes: rights on the opened file, never through a link, names
  never over another. Read-only is the right to write, Hidden is a dot in front of the name. Pictures, music and
  films tell more with `ffprobe` (optional). Used by the desktop, Start, taskbar and Dolphin (`plugins/explorer`).

- `properties/Sheet.qml`: the classic dialog of Properties and System. A new tab is a file in `properties/` with `ui` and a line in `tabs`;
  it is loaded when it is first opened.
- `notepad.qml`: a new command is a line in `fileActs`, `editActs` or `viewActs`: its menu entry and its keys.

Settings: `~/.config/muda/notepad.json`.

## Study notes
- Sizes and colours were read from the XAML of microsoft/calculator (MIT) and from pictures of the
  real programs at 100 %. No code or picture of Microsoft is here.
- unoplatform/calculator would be the real one, but carries .NET and Skia.
- The JavaScript of QML has no `matchAll`, and a function there may not be called `print`.
- `qs ipc call` takes an argument that starts with `[` apart, so file lists are sent as `files:[…]`.
- A QML property may not be called `onSomething`: it is taken for a signal handler.

## Sources
| What | From | Licence |
|---|---|---|
| `calculator/decimal.js` | MikeMcl/decimal.js 10.6.0 | MIT, `calculator/decimal-LICENCE.md` |
| `kit/icons/` | Fluent UI System Icons 1.1.348 | MIT, `kit/icons/LICENSE-MIT.txt` |
| Segoe Fluent Icons | the user's own copy, if imported | not in the repository |
