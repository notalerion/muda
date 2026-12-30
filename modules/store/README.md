# Store
Role `store`. Find, install, update and remove programs. A window of its own (`qs -p modules/store`, class `muda-store`); closing it ends all of it.

`./open [WHAT]` shows the window that is there, or starts one. WHAT: `home`, `library`, `downloads`, `mine`, `search:WORDS` or the id of a program.

|File|What|
|---|---|
|`PROTOCOL.md`|What the window and the engine (`plugins/muda-store`) say to each other|
|`sample.py`, `sample.jsonl`|A stand-in with made-up programs. It installs nothing: `MUDA_STORE_ENGINE="python3 $PWD/sample.py" qs -p .`|
|`Store.qml`|All the window knows and does, shared by the styles, draws nothing. Its head lists what a face may use|
|`Look.qml`|Colours and fonts of the style, under the names of `modules/twins/kit`|
|`shell.qml`|The window; loads `<style>/Face.qml` with `model` (Store.qml) and `look` (Look.qml)|
|`default/`, `nothing/`, `windows/`|The faces|

## For who changes a face
- An icon of the theme (`image://icon/...`) must not be loaded with `asynchronous: true`: QIcon is not safe in that thread and the window crashes now and then.
- Names, summaries and all other text of a program come from strangers: `Text.PlainText` only.
- The build file of a program made by other users is shown before it is built, for updates too (`script`, `answerScript`).

## windows
After the Microsoft Store of Windows 11 24H2 (capture: Thurrott, Windows 11 Field Guide). Title bar 48 px with the search in the middle; rail 72 px, a word under
each icon, the open one filled in the accent colour without its word; a row of large pictures, the open one wide and the next two narrow, a click slides them over
(333 ms, ease out); cards 92 px high with the button at the lower right; page of a program with a column at the left that stays while the rest scrolls.
Without a picture the large card is painted from the icon, out of focus.
Keys: just type, or Ctrl+F or Ctrl+E, to search; Enter goes to the results, arrows between them; Alt+Left or Escape back; F5 looks for new lists.

`windows/icons`: microsoft/fluentui-system-icons, MIT (`LICENSE-MIT.txt`); `store.svg` is "Shopping bags" of microsoft/fluentui-emoji, MIT.
With the owner's own Segoe Fluent Icons, `open` takes that font instead; it is never in git.
