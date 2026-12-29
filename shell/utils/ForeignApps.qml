pragma Singleton

import Quickshell
import Quickshell.Io

// Programs that say they are for another desktop only (OnlyShowIn, NotShowIn): Quickshell lists them all
Singleton {
    id: root

    property var ids: new Set()

    function has(id: string): bool {
        return root.ids.has(id);
    }

    Process {
        running: true
        command: ["sh", "-c", 'IFS=:; for d in "${XDG_DATA_HOME:-$HOME/.local/share}" ${XDG_DATA_DIRS:-/usr/local/share:/usr/share}; do grep -sHE "^(OnlyShowIn|NotShowIn)=" "$d"/applications/*.desktop; done; true']

        stdout: StdioCollector {
            onStreamFinished: {
                const here = (Quickshell.env("XDG_CURRENT_DESKTOP") || "Hyprland").split(":");
                const out = new Set();
                for (const line of text.split("\n")) {
                    const m = /([^/]+)\.desktop:(Only|Not)ShowIn=(.*)$/.exec(line);
                    if (m && m[3].split(";").some(d => here.includes(d)) === (m[2] === "Not"))
                        out.add(m[1]);
                }
                root.ids = out;
            }
        }
    }
}
