# Care (`modules/care`)

Finds and repairs what is wrong, cleans by rules, keeps backups. Shown by `services/care.qml`; the three styles only draw. Plan and reasons: `docs/plans/50-2-plan.md`.

- `repair.py`: seven areas, step by step. Repairs only switch on, start again, unmute, reconnect. The one file it may remove is a pacman lock that nobody holds. The network and update areas ask public servers (9.9.9.9, 1.1.1.1, archlinux.org, the first mirror), only when the user presses.
- `drops.py`: how often the Wi-Fi in use was lost and came back in the last 24 hours, and the likeliest reason, from the journal, only when the repair of the network looks.
- `heat.py`: whether the processor slows itself down because it is hot, only when the repair looks.
- `start.py`: how long the last ten starts took, part by part, what the sign-in screen waited for, and what each startup program used. Read once, half a minute after the shell stands, from what systemd and logind keep anyway; the boot menu, passwords and the sign-in screen are not counted. A start is slow against the others of this computer, after three of them.
- `clean.py`: rules with ages. Bin and downloads start with "never". Old packages are left to `paccache.timer`, `/tmp` to systemd. Without access times (`noatime`) the last change counts.
- `backup.py`: [restic](https://restic.net) (BSD, package `restic`), shares through `rclone` (MIT, optional). Without them the page says what is missing. A folder that is suddenly empty or lost nine of ten files (a disk that is not mounted looks so) is asked about once; until the answer the copies go on and none is thinned.
- `care.py`: `muda care ...`, the clock (`due`) and the module's switch.

Outside our own folders: `~/.config/systemd/user/muda-care.{timer,service}`, only while something is planned; switching the module off takes them away.
Password: keyring (`secret-tool`), else `~/.local/state/muda/care/secrets`, readable by the user only.
Icon `cloud_backup`: Fluent UI System Icons, `cloud_arrow_up_20_regular` (MIT).
