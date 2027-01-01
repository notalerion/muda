# Services
Role `services`. What runs on this computer (services of systemd, yours and the system's), which ports are open and who can reach them.
A window of its own (`qs -p modules/services`, class `muda-services`): it works when the shell hangs, and closing it ends every process of it.

`./open [WHAT]` shows the window that is there, or starts one. WHAT: `services`, `ports`, a service (`sshd.service`, `user:foo.service`) or a port (`8080`).
Opened from the menu, "Open Services" in the task manager, and Settings (Services; in windows Computer Management; in nothing Startup).

|File|What|
|---|---|
|`services.py`|Reads and acts: `systemctl`, `journalctl`, `ss`, `/sys/fs/cgroup`. Standard library only. Its head lists the commands|
|`Services.qml`|Search, order, questions, log, words: shared by the styles, draws nothing|
|`shell.qml`|The window (`kit/FaceWindow`); loads `<style>/Face.qml` with `model` (Services.qml) and `look` (`kit/Look`)|
|`<style>/Deeds.qml`|The buttons of a service or a port (`default`, `nothing`)|
|`<style>/{Skin,Notice,Note,Nobody,Fold}.qml`|Pieces of a style that the store uses too|
|`default/`, `nothing/`, `windows/`|The faces|

What the engine prints and a face may use: `docs/tasks/70-services-app.md`.

## How it reads
- Every 2 s while the window is open, ports every 4 s; nothing while it is minimized. systemd is asked again only when its list of units changed.
- Names in plain words come from a list in `services.py` (`KNOWN`, `PORTS`), else from the app or the description of the unit. More names: one line there.
- A program behind a new port on this computer gets one `GET /` to know whether it is a website. Ports known for something else are never asked.
- Left out: parts of the start that did their work, and single starts of apps that failed.

## Safety
- System units go through systemctl, and polkit asks. No password passes here.
- `VITAL` lists what takes the desktop, login, network, sound or shared mouse down: the window asks first and says it. Ending a program always asks.
- A program is ended through its pidfd: `SIGTERM`, after three seconds `SIGKILL`; only programs of the user.
- Favourites: `~/.config/muda/services.json`, the only file written.

## Limits
- "Everybody" means the port listens on all addresses. A firewall may still stop it; that is not looked up.
- Ports inside containers and other network spaces are not seen.

## default
Look and sizes of Caelestia's own settings (`shell/modules/nexus`): joined rows 64 px high, corners 24 and 4, its palette
(`~/.local/state/caelestia/scheme.json`), its icon font Material Symbols (Apache-2.0, a package the shell needs too).
Keys: arrows, Enter, Escape, Ctrl+F or just typing, Ctrl+1 and Ctrl+2 for the pages, Ctrl+L log, Ctrl+C address.
