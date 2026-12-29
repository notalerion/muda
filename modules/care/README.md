# Care (`modules/care`)

Finds and repairs what is wrong, cleans by rules, keeps backups. Shown by `services/care.qml`; the three styles only draw. Plan and reasons: `docs/plans/50-2-plan.md`.

- `repair.py`: seven areas, step by step. Repairs only switch on, start again, unmute, reconnect. The one file it may remove is a pacman lock that nobody holds. The network and update areas ask public servers (9.9.9.9, 1.1.1.1, archlinux.org, the first mirror), only when the user presses.
- `clean.py`: rules with ages. Bin and downloads start with "never". Old packages are left to `paccache.timer`, `/tmp` to systemd. Without access times (`noatime`) the last change counts.
- `backup.py`: [restic](https://restic.net) (BSD, package `restic`), shares through `rclone` (MIT, optional). Without them the page says what is missing.
- `care.py`: `muda care ...`, the clock (`due`) and the module's switch.

Outside our own folders: `~/.config/systemd/user/muda-care.{timer,service}`, only while something is planned; switching the module off takes them away.
Password: keyring (`secret-tool`), else `~/.local/state/muda/care/secrets`, readable by the user only.
Icon `cloud_backup`: Fluent UI System Icons, `cloud_arrow_up_20_regular` (MIT).
