# File tools (`modules/filetools`)
Search in names and contents from Start, and tools in the right click menu of Dolphin. One switch for all; off takes every file of ours away.

- `filetools.py`: the engine, standard library only. Originals stay, nothing is overwritten (`renameat2`), work happens in a hidden folder beside the result. Passwords go through a pipe.
- `tools.qml`: the window; `tools/NAME.qml`: one tool each, opened by its name, so a new one is a file there and a line in ENTRIES of `hook.py`. `parts/`: what they are made of; `Style` is the look, `Desk` the files and the way to `filetools.py`.
- `hook.py`: writes KDE service menus, the script behind Dolphin's search box and `~/.config/muda/filetools/open`; undo removes only what nobody changed.
- `programs.py`: a program from a web page. `hook.py` makes us the one that opens AppImage, .exe, .msi, .deb, .rpm and .flatpakref; one of Flathub opens its page in the Store, an AppImage starts after a yes, kept in `programs.json` for its content (SHA-256) at its place. Name and picture are read in a cage (bwrap). KDE starts AppImages by itself, so they get a type of our own.
- `plugins/muda-find`: the search program (Rust), started by `services/search.qml` while Start has words in it. No index on disk. Without it Start finds programs and settings only.

"Set as background" copies the picture into the folder of the wallpapers (once; .heic and .avif as .jpg) and the shell puts it on every screen. The words of a style: `menu` in `themes/profiles/STYLE.json`.

"Send by mail" (`mail-now` in `shell/profiles/services/desktop_files.py`) opens a new letter in the default mail program; TAKES_FILES there says how each one takes a file. One that is not in it, and mail in the browser, gets a notice and no letter.

Archives: Ark's entries stay in `default`; where `modules/files` gives a style its own Dolphin ours take their place. "Previous versions" belongs to `modules/care`; its page says so when there is no backup.
Limits of the search: texts 20 MB, documents 50 MB, 16 MB of text out of one, `pdftotext` 3 at once with 256 MB and 10 s each, 200 hits; the program itself 2 GB of address space. Never `rga` or pandoc: eleven at once took 17 GB.

|Used|For|Licence|
|---|---|---|
|`ignore`, `grep-*` (ripgrep), `zip`, `serde`|search|MIT or Apache-2.0|
|poppler, libvips, qpdf, ffmpeg, 7-Zip, libarchive, udisks2|called as programs|GPL, LGPL, Apache-2.0, LGPL/GPL, LGPL, BSD, GPL|
|`parts/icons/check-*.svg`|Fluent UI System Icons|MIT, `parts/icons/LICENSE-MIT.txt`|
