# muda-store
The engine of the Muda Store. `muda-store serve` talks to the window in JSON lines: `modules/store/PROTOCOL.md`. Build: `./build.sh` (cargo).

|File|Does|
|---|---|
|`catalog.rs`|reads the AppStream lists of the system and of Flathub and `pacman -Si`, makes one entry of what is one program, searches|
|`local.rs`|what is installed, from where, what has a newer version (from `modules/updates`)|
|`app.rs`|page of a program, permissions in plain words, pictures (only from dl.flathub.org, https, 8 MB, 200 MB kept)|
|`aur.rs`|AUR: shows the files, builds in bubblewrap without the user's files and session|
|`jobs.rs`|one thing after the other, progress, cancel, faults|
|`mine.rs`|the list for another computer|
|`home.json`|what stands on Home: only our choice, nothing is measured or sent|

Rights are only in `modules/store/system/muda-store-root` (pkexec). Updating everything is `modules/updates`.
The lists are kept in `~/.cache/muda/store` and read again only when they change.

Read before writing, no code copied: FormalStudio/store (MIT) for building and for the administrator's part, oktayyavuz/depot (GPL-3.0) for
what to look for in AUR files, thallium-os/thallium-store (GPL-3.0). Crates: flate2, libc, roxmltree, serde, serde_json, sha2 (all MIT or Apache-2.0).
