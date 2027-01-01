# Security (`modules/security`)

Four modes, apps in tunnels, a firewall, a kill switch and a check. Off until the user chooses a mode; every change has its way back.

| Part | Runs as | What it does |
|---|---|---|
| `system/muda-net` | root, through polkit | One state (`/etc/muda/net.json`), one `apply`; firewall, tunnels, DNS, network card, clock. Says how it is in `/run/muda-net/status.json` |
| `system/setup` | root, once | Puts `muda-net`, its polkit rules, the unit and the NetworkManager hook in place, or takes them away. Switches nothing on |
| `security.py` | the user | Turns a mode into a wish for `muda-net`, opens apps their way, tests, vault |
| `modes.json`, `compartments.json`, `browser/*.js` | data | What a mode means, which apps there are, how the browsers are set |
| `profiles/services/security.qml` | the shell | Shows and asks; decides nothing |

- **An app in a tunnel** lives in a network namespace that holds only the WireGuard interface. There is no rule to forget: without the tunnel there is no network.
- **Stricter** needs no password, **looser** does. `muda-net` compares both states itself.
- **Home** is decided by `muda-net` alone (`here` in its status; `/run/muda-net/here.json`): a Wi-Fi with a password by its connection, a cable by its connection and the hardware address of the router, a Wi-Fi without a password never. Others that need to know read `here`, never `trusted`.
- What can cut the network waits 30 seconds for "Keep"; without an answer a systemd timer goes back.
- The user's own modes: `~/.config/muda/security-modes.json`, same form as `modes.json`.
- `muda security status|mode NAME|open APP|check` does the same without the shell.

Optional programs: `wgcf` (free tunnel), `mat2` (hidden data), `gocryptfs` (vault), `arch-audit` (known holes). Without one, its row says so.

## What it does not do
Whoever runs the tunnel sees the address; an account knows its owner; a harmful program sees what the user sees; only disk encryption protects a computer that somebody takes. The pages say this too.
