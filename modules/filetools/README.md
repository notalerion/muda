# File tools (`modules/filetools`)
Search in names and contents from Start, and tools in the right click menu of Dolphin. One switch for all; off takes every file of ours away.

- `filetools.py`: the engine, standard library only. Originals stay, nothing is overwritten (`renameat2`), work happens in a hidden folder beside the result. Passwords go through a pipe.
- `tools.qml`, `Look.qml`: one window for all tools; only `Look.qml` knows the styles.
- `hook.py`: writes KDE service menus, the script behind Dolphin's search box and `~/.config/muda/filetools/open`; undo removes only what nobody changed.
- `plugins/muda-find`: the search program (Rust), started by `services/search.qml` while Start has words in it. No index on disk. Without it Start finds programs and settings only.

Archives: Ark's entries stay in `default`; in windows and nothing ours take their place. "Previous versions" belongs to `modules/care`; its page says so when there is no backup.
Limits of the search: texts 20 MB, documents 50 MB, 16 MB of text out of one, `pdftotext` 3 at once with 256 MB and 10 s each, 200 hits; the program itself 2 GB of address space. Never `rga` or pandoc: eleven at once took 17 GB.

|Used|For|Licence|
|---|---|---|
|`ignore`, `grep-*` (ripgrep), `zip`, `serde`|search|MIT or Apache-2.0|
|poppler, libvips, qpdf, ffmpeg, 7-Zip, libarchive, udisks2|called as programs|GPL, LGPL, Apache-2.0, LGPL/GPL, LGPL, BSD, GPL|
|`icons/check-*.svg`|Fluent UI System Icons|MIT, `icons/LICENSE-MIT.txt`|
