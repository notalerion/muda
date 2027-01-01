# The store's engine and its window

`muda-store serve` (built into `build/plugins/muda-store`) reads one JSON object a line and writes one JSON object a line. It ends when its input
closes. `modules/store/sample.py` answers the same way from `sample.jsonl`, with made-up programs; it installs nothing.

Contract 1. Fields are added, never renamed. The window ignores what it does not know.

## Lines
|Direction|Shape|
|---|---|
|to the engine|`{"id": 7, "do": "search", ...}`; `id` is a number chosen by the window|
|answer|`{"id": 7, "ok": true, ...}`, exactly one for each request, in any order|
|no|`{"id": 7, "ok": false, "error": "offline", "text": "There is no connection.", "detail": "..."}`|
|event|`{"event": "job" \| "changed", ...}`, no `id`|

`text` is a whole plain sentence in English, always one of the list at the end: give it to `tr()`. `detail` is what the program said, only for "Show details".
All other text (names, summaries, notes) comes from strangers: show it with `Text.PlainText`. It already is in the user's language where the list has it.
Sizes are bytes, times are seconds since 1970, 0 or "" is unknown. Paths are absolute. Lines end paragraphs in long text; `• ` starts a point.

## Shapes
**card**, in every list:
```
{"key": "org.mozilla.firefox", "name": "Firefox", "summary": "Browse the web", "icon": "/path.png" | "firefox" | "",
 "state": "none" | "installed" | "update", "source": "system" | "flathub" | "aur" | "other", "verified": true, "kind": "app" | "package"}
```
`key` names one program whatever the source; keep it, do not take it apart. `icon` is a path (starts with `/`), a name of the icon theme, or nothing.
`source` is the one that is installed, or the one that would be. `other`: put there by hand, or a package that nobody offers any more; "": not known yet, so no warning. `kind` "package": no window, for example a command or a library.
What a program is doing now is not in the card: look for its `key` in the jobs.

**job**, one thing that is done or waits:
```
{"job": 3, "key": "org.mozilla.firefox", "name": "Firefox", "icon": "firefox", "verb": "install" | "remove" | "update" | "updateAll", "source": "flathub", "copy": "org.mozilla.firefox",
 "state": "waiting" | "working" | "done" | "failed" | "cancelled",
 "phase": "password" | "lock" | "download" | "build" | "install" | "remove" | "finish" | "",
 "progress": 0.42, "done": 12000000, "total": 30000000, "cancel": true, "error": "", "text": "", "detail": "", "at": 1767100000}
```
`progress` is 0 to 1, or -1 when it cannot be known. `cancel`: whether it can be stopped now. One is worked on at a time, the others wait.

## Requests
|`do`|With|Answer|
|---|---|---|
|`hello`|`lang` ("pt_PT", optional)|`protocol` 1, `sources` {`system`, `flathub`, `aur`: true or false}, `listsAt`, `stale` (true: "Update first" before the system's programs), `updates` (number), `ready`|
|`home`||`hero` [{`card`, `line`, `picture`}] (the first is today's), `rows` [{`id`, `title`, `apps`: [card]}]|
|`row`|`row`, `from` 0, `count` 60|`title`, `total`, `apps`: a whole row of home|
|`search`|`text`, `count` 60|`text` (as asked), `total`, `apps`. Only the lists on this computer, nothing leaves it. An older answer can be thrown away by `text`|
|`searchAur`|`text`|the same, from the AUR. **Sends the text to aur.archlinux.org**, so only when the user asks for it ("Look among programs made by other users")|
|`app`|`key`|see below|
|`picture`|`key`, `index`, `size` "small" or "large"|`path` of a picture in the cache; loaded once|
|`plan`|`key`, `verb` "install" or "remove", `source` optional; for "remove" also `entry`, an id of the menu, in place of `key`|what it would do, before it does it: see below|
|`install`|`key`, `source` optional, `seen` for the AUR|`job`|
|`remove`|`key`, `source` and `copy` (its name there) optional: which of several copies, that one or `gone`, `data` true also removes the program's own files (Flathub only), `running` true: also while it is open, else `error` "open"|`job`|
|`close`|`key`, `source` and `copy` as for `remove`|asks each window of it to close, as the cross does, and waits for its end, two minutes at most: `running` as in `plan`. Ends nothing by force|
|`update`|`key`, `seen` for the AUR|`job`; only for a program from Flathub or the AUR. Those of the system go together: `updateAll`|
|`updateAll`||`job`: the whole system, through `modules/updates`|
|`cancel`|`job`||
|`clear`||forgets the jobs that ended|
|`jobs`||`jobs`: [job], oldest first|
|`library`||`apps`: [card and `version`, `newVersion`, `size`, `at`, `open`: true when it can be opened, `keep`: true when it cannot be removed], `updates`: number|
|`cards`|`keys`: [`key`]|`apps`: [card] as they are now, `gone`: [`key`] of what is nowhere any more, so not installed either|
|`look`||looks whether somebody else installed, updated or removed something; says `changed` if so. Costs nothing when not: for each time the window comes to the front|
|`open`|`key`, `source` optional|starts it|
|`script`|`key`|for the AUR: see below|
|`export`|`path`, `without`: [entry `ref`]|`count`; writes the list. A file that is there is not written over: `error` "exists", unless `replace` true|
|`mine`||`entries`: what `export` would write|
|`import`|`path`|`entries`: [entry]; installs nothing|
|`installList`|`refs`: [`ref`] of the last `import`|`jobs`: [number], `left`: [key] of the AUR, not installed: each needs its build file seen, so `script` and then `install` with `seen`, one by one|
|`refresh`||looks for new lists of Flathub; those of the system come only with `updateAll`|

**app**: a card and
```
"about": "long text", "developer": "", "licence": "MPL-2.0", "free": true, "homepage": "https://...", "version": "128.0", "newVersion": "", "released": 0,
"download": 0, "size": 0, "categories": ["Internet"], "open": true, "entry": "firefox", "keep": false,
"pictures": [{"index": 0, "width": 1600, "height": 900, "caption": ""}],
"news": [{"version": "128.0", "at": 0, "text": ""}],
"permissions": [{"icon": "folder" | "network" | "camera" | "sound" | "devices" | "screen" | "system" | "safe", "text": "Can read and change all your files", "level": "fine" | "note" | "care"}],
"sources": [{"source": "system", "name": "The system", "id": "firefox", "version": "", "size": 0, "installed": true, "best": true, "verified": true, "unsafe": false}],
"aur": null | {"votes": 0, "popularity": 0.0, "updated": 0, "submitted": 0, "maintainer": "", "orphan": false, "outdated": 0}
```
`entry`: its id in the menu, "" when it is not here or here from two places.
`permissions` is empty where nothing limits the program; `sandbox` false then says so. Texts of permissions are from the engine, for `tr()`.

**plan**: `adds` [{`name`, `size`}], `removes` [`name`] (what goes with it, or is replaced), `download`, `size` (more on the disk, or less when negative), `ask` true when the
window has to show it before going on (something is removed, or it comes from the AUR), `refuse` "" or a sentence why it cannot be done, `error` its word.
For "remove" it takes `copy` too and says `card`, `source` and `copy` (the copy that goes: hand both to `remove`), `stays` [`source`] (copies from other places that stay) and `entries` [id in the menu] (what goes from there),
`running` "window", "hidden" (it runs and shows none) or "".

**script** (AUR, before `install`): `files` [{`name`, `text`, `diff`: what changed since the user last built it, or ""}], `first`: never built here, `notes` [sentence for `tr()`:
what is unusual in it], `seen`: a word to hand to `install`, which refuses when the files are no longer these.

**entry** of the list: `{"ref": "flathub:org.gimp.GIMP", "name": "GIMP", "icon": "", "source": "system" | "flathub" | "aur" | "other", "state": "none" | "installed" | "missing", "kind": "app" | "package"}`.
`other` is only named, `missing` is not in any list any more; neither can be installed from the file.

## The file
`muda-programs.json`, for the store and for the installer of the system: `{"format": 1, "kind": "muda-programs", "programs": [{"source": "system", "id": "firefox", "name": "Firefox"}]}`.
Only what the user asked for, not what came along with it. No computer, no user, no path in it.

## Events
`{"event": "job", "job": {job}}`: at most five a second for each. `{"event": "changed", "what": "library" | "lists"}`: ask again, with `cards` for every card that is kept.
`{"event": "more", "key": "...", ...}`: fields of **app** that take a while (`download`, `size`, `permissions`, `sandbox`, `aur`), some seconds after the answer. Put them over those of the page.

## One question without a window
`muda-store opens TYPE LANG` (`application/epub+zip pt_PT`) says one line and ends: `{"ok": true, "type": TYPE, "apps": [card and "size"]}`, at most three that say in
the lists that they open this kind of file, the best first. `size` is 0 where it is not known. It reads only the lists on this computer. Asked by `shell/profiles/services/offers.qml`.

`muda-store twice LANG` says `{"ok": true, "programs": [{"key", "name", "copies": [{"source", "id", "entries": [id in the menu]}]}]}`: programs that are here from more than one
place. Two are one program when the lists give them the same id, or the same name and the same web address; the name alone is not enough. It waits while pacman works and
asks nobody outside. Asked by `shell/profiles/services/twice.qml`.

## Faults
|`error`|`text`|
|---|---|
|`offline`|There is no connection.|
|`stale`|Update first: the lists of the system are too old.|
|`locked`|Another program is installing something. It goes on when that is done.|
|`password`|Nothing was changed: the password was not given.|
|`refused`|This computer does not let you install programs.|
|`space`|There is not enough room on the disk.|
|`conflict`|It cannot be together with another program that is installed.|
|`files`|Files of another program are in its place.|
|`keys`|The signature of the download is not right, so it was not installed.|
|`download`|The download failed.|
|`build`|It could not be built on this computer.|
|`changed`|Its build file changed. Look at it again.|
|`unseen`|Look at its build file first.|
|`protected`|The system or Muda needs it, so it stays.|
|`needed`|Other programs need it, so it stays.|
|`gone`|This program is no longer offered.|
|`byhand`|It was put there by hand, so the store does not know its files.|
|`missing`|A part that is needed for this is not installed.|
|`rootcopy`|The part for the administrator is not on this computer yet. Once, in a terminal: muda root-copy|
|`exists`|There already is a file with this name.|
|`file`|This file cannot be read.|
|`open`|It was opened in the meantime, so it was not removed. Close it, then try again.|
|`busy`|This is already being done.|
|`battery`|The battery is too low. Plug it in first.|
|`news`|There is news to read first, in Settings, Updates.|
|`request`|The store asked for something it does not know.|
|`other`|It did not work. With the last words of the program, where it said some: `It did not work: …`, those are not translated|
