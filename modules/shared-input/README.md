# Shared Mouse, Keyboard and Clipboard (`modules/shared-input`)

Optional `muda` module that pairs [`lan-mouse`](https://github.com/feschber/lan-mouse) with **one** event-driven Python companion process replacing the older five-daemon stack (`clipboard-sync`, `shared-input-revive`, `shared-input-announce`, `shared-input-cable`, and `shared-input-guard`).

Off by default: while `enabled = false`, both systemd user units skip execution via `ExecCondition` and nothing listens on the network or runs in the background.

## Components

- `module.json`, `hook.py`, `apply.sh`, `undo.sh`, `check.sh` — `docs/MODULES.md` manifest (`provides: "shared-desk"`, `needs: ["python3", "systemctl", "lan-mouse", "wl-paste"]`) and lifecycle hooks. `apply` syncs module settings into `shared-input.toml` while keeping configured `peers`, verifies a confirmed peer and an answering compositor socket exist, installs and starts muda's own `muda-lan-mouse.service` + `muda-shared-input.service` units (skipping restarts when nothing changed, and never touching a user's unmanaged `lan-mouse.service`); `undo` stops and removes only what muda started and fails if any unit stays active; `check` compares real systemd unit state, installed units, and rendered config against the module switch.
- `shared_input.py` — the commands and `status`; what they do stands in `config.py` (settings as one table of checks, both files written atomically, limits and who is trusted), `units.py` (units, on, off, apply), `pairing.py` (finding, adding, moving and removing computers) and `compositor.py` (does the session answer).
- `companion.py` — the one process beside lan-mouse (`PartOf=muda-lan-mouse.service`, standard library and `python-cryptography` only): the loop, one journal for all, one state file. `waits.py` is the one way to try again later. The rest by subject:
  - **Encrypted clipboard & optional file sync**, `channel.py` (socket, watching, sending, receiving), `clip.py` (kinds, limits, files, lock) and `wire.py` (the protocol): Preserves the `clipsync1` UDP protocol (X25519 ephemeral key exchange authenticated with ECDSA P-256 signatures from `lan-mouse.pem`, HKDF-SHA256 session keys, ChaCha20-Poly1305 AEAD datagrams, 4096-packet anti-replay window, selective-ack transfer, and echo loop suppression). `files` is off by default; when enabled, copied file batches must stay under `file_max_mb` total, non-regular files/symlinks/FIFOs (`O_NOFOLLOW | O_NONBLOCK`) are refused, and received files land in one folder (`~/Downloads/SharedDesk` by default) with mode `0600`, sanitized UTF-8 names, never overwriting or auto-opening.
  - **Fail-closed session lock**, `clip.py`: Blocks clipboard and file sync in both directions whenever `$XDG_RUNTIME_DIR/muda-session-locked` is `1`, `loginctl` reports any active user session locked, or lock state cannot be determined.
  - **Portal, X11-fallback & compositor-restart recovery**, `alive.py`, `compositor.py`: Follows `muda-lan-mouse.service` and `xdg-desktop-portal-hyprland.service` over one `journalctl -f` stream plus an `inotify` watch on `$XDG_RUNTIME_DIR/hypr` (zero polling timers), checks `lan-mouse-socket.sock` once after startup, waits for the current session's compositor socket to answer before restarting, restarts `muda-lan-mouse.service` automatically if `lan-mouse` fell back to the `x11` emulation backend in a Wayland session or `HYPRLAND_INSTANCE_SIGNATURE` changed, re-enables exited capture/emulation once `org.freedesktop.portal.Desktop` answers on the session bus, and cycles active clients after a portal restart.
  - **Held-key & submap guard**, `held.py`: Shares the same journal stream to release locally held keys (`evdev` `EVIOCGKEY`) on capture start, enter Hyprland's `sharedinput` submap while input is captured, suppress edge-crossing ping-pong bounces, nudge the cursor off portal barriers on release, and guarantee submap reset on exit (`ExecStopPost`).
  - **Optional mDNS announce**, `announce.py`: When `announce = true`, supervises `avahi-publish` (`_muda-input._udp`) via `SIGCHLD` with zero polling timers, advertising a neutral fingerprint prefix (`muda-<hex8>`) rather than any machine hostname.
- `config.example.toml` — Reference configuration using RFC 5737 / RFC 3849 documentation addresses.
- `systemd/muda-lan-mouse.service` & `systemd/muda-shared-input.service` — Reference templates for the user units installed and removed automatically by `shared_input.py`.
- `tests/test_shared_input.py` & `tests/test_shared_desk.py` — Offline `unittest` suites using loopback (`127.0.0.1`) and temporary directories only.

## Security & Wakeup Model

- **Pinned addresses and confirmed fingerprints only**: Outgoing `lan-mouse` connections do not verify server certificates, so `config.py` refuses hostnames for peers and never writes `hostname` to `lan-mouse/config.toml`. Every peer requires pinned IP literals (`ips`) and `confirmed = true` on its 32-byte SHA-256 certificate fingerprint.
- **Pinned LAN IPs do not authenticate across different networks**: A private IP address (`192.168.x.y`, `10.x.y.z`, etc.) does not identify a machine when connected to another network, where the same private address may belong to a stranger and outgoing `lan-mouse` does not verify its certificate. Turn the module off (`shared_input.py off`) outside the trusted LAN or use an authenticated tunnel address (such as WireGuard).
- **Role enforcement**:
  - `give`: Sends keyboard, mouse, and clipboard to configured peers; writes an empty `[authorized_fingerprints]` table for `lan-mouse` and refuses all incoming clipboard messages in `channel.py`.
  - `receive`: Authorizes confirmed peers for incoming control and clipboard; writes no `[[clients]]` so local input is never captured, and never sends local clipboard contents.
  - `both`: Bidirectional input and clipboard with confirmed peers.
  - `auto`: Resolves to `give` when a battery power supply is present and `receive` otherwise.
  - With a hand-written `$XDG_CONFIG_HOME/lan-mouse/config.toml`, `shared_input.py sync` leaves that file alone (and `apply`/`set`/`on`/`peer add` refuse to overwrite it), so `role` does not control who is authorized in `lan-mouse`.
- **Password-manager filtering**: Clipboard entries advertising `x-kde-passwordmanagerhint`, `x-kde-passwordmanager`, `sensitive`, or `*passwordmanager*` MIME types are skipped before reading clipboard data and are never transmitted.
- **Bind only when enabled**: When `enabled = false`, `clipboard = false`, or no confirmed IPv4 peers exist, `channel.py` binds no UDP socket and spawns no `wl-paste --watch` process. When all configured IPv4 peer addresses are loopback (`127.0.0.0/8`), it binds `127.0.0.1` instead of `0.0.0.0`.
- **No idle polling**: When idle and offline, `selectors.select` blocks with `timeout = None` except for exponential reconnect backoff (`2 s` doubling up to `300 s`) when probing unreachable clipboard peers or waiting on a down portal. No network profile edits (`nmcli`), firewall edits, or package-manager hooks exist.

## Installation (Manual / Optional)

1. Link or copy this directory to `$XDG_CONFIG_HOME/muda/shared-input` and the two units in `systemd/` to `$XDG_CONFIG_HOME/systemd/user/`.
2. Copy `config.example.toml` to `$XDG_CONFIG_HOME/muda/shared-input.toml` (untracked per-machine file), replace the RFC 5737/3849 documentation addresses with your peer's pinned LAN/tunnel IP, set its verified `lan-mouse.pem` fingerprint (`shared_input.py fingerprint`), and set `confirmed = true`.
3. Enable the module:
   ```sh
   python3 -I "$XDG_CONFIG_HOME/muda/shared-input/shared_input.py" on
   ```

## Held-Key Guard: What Is Covered and What Is Not Covered Yet

On capture activation, `Guard` queries local keyboard nodes (`/dev/input/by-path/*-kbd` and `/dev/input/by-id/*-kbd`) with the `EVIOCGKEY` ioctl and dispatches a synthetic key-up (`hl.dsp.send_key_state` with XKB keycode `evdev + 8`) to the focused Hyprland window for each depressed key (`1..0xff`), preventing modifiers or push-to-talk keys pressed before crossing from sticking locally when their physical release is routed to the remote machine.

**Not covered yet (known gaps requiring nested-session verification or upstream patches):**

1. **Activation-to-journal race window**: A key physically released in the brief interval after the portal/`lan-mouse` activates capture and before `companion.py` reads the journal line and queries `EVIOCGKEY` is no longer depressed in the kernel bitmap, so its release went to the peer without a local synthetic key-up.
2. **Receiver-side stuck keys on return crossing (`lan-mouse` 0.11.0)**: Local `EVIOCGKEY` only releases keys held on the *capturing* sender. Keys pressed while controlling the *receiver* and released while returning across the edge can stick on the receiver due to `lan-mouse` 0.11.0's return-capture race and unawaited Wayland queue flush (addressed by upstream `lan-mouse-stuckkeys.patch`, not by `companion.py`).
3. **Receiver XKB layout modifiers (`AltGr` / `ISO_Level3_Shift`)**: Stock `lan-mouse` 0.11.0 uses a fixed modifier table on `wlroots` virtual keyboards rather than `xkb_state` from the compositor keymap (`AltGr` behaves as `Alt` without `lan-mouse-stuckkeys.patch`).
4. **`/dev/input/*-kbd` read permission**: `EVIOCGKEY` requires read access to `/dev/input/by-path/*-kbd` or `/dev/input/by-id/*-kbd` (e.g. seat ACL or `input` group). Without read permission, `held_codes()` returns empty and cannot synthesize key-ups.
5. **Pointer buttons and high evdev keycodes (`>= 0x100`)**: `codes_in_bitmap()` intentionally filters `1..0xff` keyboard keys and does not synthesize button-up events for held mouse buttons (`BTN_LEFT`, etc.) or extended codes `>= 0x100`.
6. **Hyprland `sharedinput` submap untested under live capture**: Submap switching (`hl.dsp.submap("sharedinput")`) and key-up synthesis (`hl.dsp.send_key_state`) target the `sharedinput` submap defined in `hypr/hyprland/keybinds.lua` (manual escape `CTRL+ALT+SHIFT+Escape`), which has not yet been verified against a live capture in a nested session.
7. **`layer-shell` send-error active-client retention**: Without a compositor capture-query plugin, if `lan-mouse` 0.11.0 releases a `layer-shell` capture on a network send error without clearing its active client, the next capture to the same client may not emit a fresh `entering client` log line.
8. **`xdg-desktop-portal-hyprland` <= 1.5.0 EIS descriptor leak**: Stock `xdg-desktop-portal-hyprland` 1.5.0 leaks an EIS socket file descriptor per `InputCapture` session (fixed upstream in PR #449 / releases > 1.5.0).

## Running Tests

Offline unit tests use only `127.0.0.1` loopback sockets and temporary directories:

```sh
python3 -m unittest discover -s modules/shared-input/tests -v
```

## License

GPL-3.0-or-later. Derived from an earlier GPL-3.0 version.
