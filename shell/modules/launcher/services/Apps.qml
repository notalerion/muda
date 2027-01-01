pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Models
import qs.pieces
import qs.services
import qs.utils

Singleton {
    id: root

    function launch(entry: DesktopEntry, another = false, how = ""): void {
        appDb.incrementFrequency(entry.id);
        NewPrograms.opened(entry.id);

        // Dolphin opens one way everywhere: so it has the look of the style, and follows it
        if (entry.id === "org.kde.dolphin")
            Starting.run(entry.id, entry.name, { command: [`${Paths.modules}/files/open`, "--dolphin"], another: another });
        else if (entry.runInTerminal)
            AppRun.role("terminal", ["-e", `${Quickshell.shellDir}/assets/wrap_term_launch.sh`, ...Cards.wrap(entry.id, entry.command, how)]);
        else
            Starting.run(entry.id, entry.name, { command: AppRun.apart(Cards.wrap(entry.id, entry.command, how)), directory: entry.workingDirectory, environment: AppRun.environment, another: another });
    }

    readonly property list<QtObject> list: appDb.apps
    readonly property var fields: ({ i: "id", c: "categories", d: "comment", e: "execString", w: "startupClass", g: "genericName", k: "keywords", t: "name" })

    function search(typed: string): var {
        const prefix = GlobalConfig.launcher.specialPrefix;
        const kind = typed.startsWith(prefix) && typed[prefix.length + 1] === " " ? typed[prefix.length] : "";
        const field = root.fields[kind] ?? "name";
        const words = root.fields[kind] ? typed.slice(prefix.length + 2) : typed;
        const found = Find.likest(root.list, words, field === "name" ? a => a.name : a => `${a[field]} ${a.name}`);
        const said = words.trim().toLowerCase();
        const rest = kind === "" && said !== "" ? root.list.filter(a => !found.includes(a)) : [];
        const described = found.length === 0 ? Find.find(rest, said, a => `${a.id} ${a.genericName}`) : rest.filter(a => `${a.id} ${a.genericName}`.toLowerCase().includes(said));
        const entries = [...found, ...described].map(a => a.entry);
        return kind === "t" ? entries.filter(a => a.runInTerminal) : entries;
    }

    AppDb {
        id: appDb

        path: `${Paths.state}/apps.sqlite`
        favouriteApps: GlobalConfig.launcher.favouriteApps
        entries: Programs.list.filter(a => !Strings.testRegexList(GlobalConfig.launcher.hiddenApps, a.id) && !ForeignApps.has(a.id))
    }
}
