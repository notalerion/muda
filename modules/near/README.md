# Phones and near devices (`modules/near`)

| Part | What it does |
|---|---|
| `phone.py` | Speaks with kdeconnectd over D-Bus, one command per call; what the phones say is watched by `muda-core phones`. Also webcam (scrcpy) and Bluetooth (obexd) |
| `nearby.py` | LocalSend 2.2 with the standard library and `openssl`: finds, asks, receives, sends. Wishes on stdin, events on stdout |
| `bluetooth.py` | Takes files that paired devices send by Bluetooth, through an obexd of its own that offers nothing else |
| `menu` | "Send to…" in the menu of KDE's file manager: `on` (until the user takes it out), `off`, `status` |
| `profiles/services/near.qml` | Starts both only when needed; the styles draw |

- `nearby.py` runs while this computer is visible or the window to send is open. Key, certificate and known devices: `~/.local/state/muda/near/`, readable by the user only.
- A known device is recognised by its certificate, never by its name or address; each transfer is asked about, also from a known one. Names of files cannot leave the folder.
- Ports: 53317 (LocalSend), 1714-1764 (KDE Connect). The firewall of `modules/security` opens them in home networks; mode Strict stops both.
- `bluetooth.py` runs only while its switch is on, Bluetooth is on and the mode is not Strict. While the screen is locked it refuses.
- `muda near FILES` opens the window with them.

Needs `python-gobject` and `openssl`. Optional: `kdeconnect` (phones), `sshfs` (photos), `scrcpy` and `v4l2loopback-dkms` (webcam), `bluez-obex` (Bluetooth), `qrencode` (code).

Protocol: https://github.com/localsend/protocol. Icons: Fluent UI System Icons 1.1.348 (MIT); dot icons from dotware (GPL-3.0), those of phone, tablet, tv, computer, camera and bell are Fluent's put on the dot grid.
