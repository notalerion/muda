// SPDX-License-Identifier: GPL-3.0-or-later
// Says once that a program put itself into the start: heard from the autostart folders, the list is that of plugins/muda-core
// New: looked at ProfileFiles.qml, which hears its folders the same way
pragma ComponentBehavior: Bound

import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import qs.modules.nexus
import qs.utils
import "startups.js" as Startups

Scope {
    id: root

    readonly property string ownFolder: `${String(Quickshell.env("XDG_CONFIG_HOME") || "") || `${Paths.home}/.config`}/autostart`
    readonly property list<string> sharedFolders: (String(Quickshell.env("XDG_CONFIG_DIRS") || "") || "/etc/xdg").split(":").filter(Boolean).map(f => `${f}/autostart`)
    property list<string> folders: []
    property var known: null

    function look(): void {
        lister.call(["task-monitor", "--startup"], apps => {
            if (!Array.isArray(apps))
                return;
            const news = root.known === null ? [] : Startups.news(root.known, apps);
            const now = Startups.remembered(root.known ?? [], apps);
            if (now.join("\n") !== root.known?.join("\n")) {
                root.known = now;
                seenFile.setText(JSON.stringify({ format: 1, ids: now }));
            }
            news.forEach(app => root.tell(app));
        });
    }

    function programItReallyStarts(app: var): DesktopEntry {
        const entry = DesktopEntries.heuristicLookup(app.id.replace(/\.desktop$/, ""));
        return entry && Startups.whatRuns(entry.command.map(word => `"${word}"`).join(" ")) === Startups.whatRuns(app.command) ? entry : null;
    }

    function tell(app: var): void {
        const entry = root.programItReallyStarts(app);
        const unnamed = `${app.name}.desktop` === app.id;
        const name = Startups.plain(entry?.name ?? (unnamed ? Startups.program(app.command) : app.name), 60);
        const stays = Tr.tr("Turning it off does not remove the program.");
        notices.tell(Tr.tr("%1 now starts when you sign in").arg(name), entry ? stays : `${Tr.tr("It runs: %1").arg(Startups.plain(app.command, 120))}\n${stays}`, app.icon || entry?.icon || "preferences-system", {
            quietable: true,
            buttons: [["default", Tr.tr("Settings")], ["off", Tr.tr("Turn off")], ["settings", Tr.tr("Settings")]],
            pressed: key => key === "off" ? root.turnOff(app.id, name) : WindowFactory.openPage("startup")
        });
    }

    function turnOff(id: string, name: string): void {
        lister.call(["task-monitor", "--startup", id, "off"], said => {
            if (!Array.isArray(said))
                notices.tell(Tr.tr("%1 could not be turned off").arg(name), "", "dialog-warning", {
                    buttons: [["default", Tr.tr("Settings")], ["settings", Tr.tr("Settings")]],
                    pressed: () => WindowFactory.openPage("startup")
                });
        });
    }

    FileView {
        id: seenFile

        path: `${Paths.kept}/startup-seen.json`
        atomicWrites: true
        blockLoading: true
        printErrors: false
    }

    Process {
        running: true
        command: ["mkdir", "-p", root.ownFolder, Paths.kept]
        onExited: {
            root.known = Startups.read(seenFile.text());
            root.folders = [root.ownFolder, ...root.sharedFolders];
            installationSettled.restart();
        }
    }

    Instantiator {
        model: root.folders

        FolderListModel {
            required property string modelData

            folder: `file://${modelData}`
            showDirs: false
            nameFilters: ["*.desktop"]
            onCountChanged: installationSettled.restart()
        }
    }

    Timer {
        id: installationSettled

        interval: 2000
        onTriggered: root.look()
    }

    HelperProcess {
        id: lister

        script: `file://${Paths.core}`
        limit: 10
    }

    Notices {
        id: notices

        app: Tr.tr("Startup apps")
    }
}
