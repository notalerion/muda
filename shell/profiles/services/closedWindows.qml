// SPDX-License-Identifier: GPL-3.0-or-later
// The windows closed last, only in memory, and opening them again. hypr/hyprland/closed_windows.lua tells where one was;
// what it worked on is read while it is in use, for a program that ends takes that with it.
// New: looked at openAgain.qml, which knows the whole desktop of the last time; it starts the program here too.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Caelestia.Models
import Caelestia.I18n
import qs.services
import qs.utils

Scope {
    id: root

    required property var apps
    required property var again

    readonly property int most: 10
    // Browsers say it at the end of the title, in the language of the person
    readonly property var privately: /priva|privé|incogni|incógni|inkognito|anonym|anónim|приват|инкогнито|隐私|無痕|无痕|シークレット|プライベート/i
    readonly property var asksForSecrets: /pinentry|askpass|polkit|gcr-prompter|kwallet|tor.?browser|mullvad/i
    readonly property string filesId: "org.kde.dolphin"

    // As openagain.py takes them, the last one at the end
    property var list: []
    readonly property var last: root.list[root.list.length - 1] ?? null
    readonly property string name: root.last ? root.nameOf(root.last) : ""
    readonly property string about: root.last ? [root.name, root.last.shownFolder].filter(t => t !== "").join(" · ") : ""

    // { address: { kind, folder, files } } of the windows that are open
    property var work: ({})
    property string inUse: Hyprland.activeToplevel?.address ?? ""

    function nameOf(win: var): string {
        return root.apps.identity(win.class).name || win.class;
    }

    function kindOf(windowClass: string): string {
        const entry = ProgramFiles.byId(root.apps.desktopId(windowClass));
        if (!entry || root.asksForSecrets.test(windowClass))
            return "";
        if (entry.id === root.filesId)
            return "files";
        return entry.noDisplay ? "" : entry.categories.includes("TerminalEmulator") ? "terminal" : "program";
    }

    function workFrom(kind: string, text: string): var {
        if (kind === "program")
            return { kind, folder: "", files: text.split("\n").filter(f => f !== "") };
        return { kind, folder: kind === "files" ? JSON.parse(text).data : text.trim(), files: [] };
    }

    function look(): void {
        const address = root.inUse;
        const win = Hypr.windowFacts[address]?.ipc;
        const kind = win?.class ? root.kindOf(win.initialClass || win.class) : "";
        if (kind === "" || kind === "program" && root.work[address])
            return;
        reader.call([kind, String(win.pid)], said => {
            if (said.ok && !Hypr.closed[address])
                root.work = Object.assign({}, root.work, { [address]: root.workFrom(kind, said.text) });
        }, null);
    }

    function isPrivate(windowClass: string, title: string): bool {
        const isBrowser = ProgramFiles.byId(root.apps.desktopId(windowClass)).categories.includes("WebBrowser");
        return isBrowser && root.privately.test(title.split(/ [-–—] /).pop());
    }

    function remember(win: var): void {
        const own = root.work[win.address];
        const others = Object.assign({}, root.work);
        delete others[win.address];
        root.work = others;
        const kind = win.class ? root.kindOf(win.class) : "";
        if (kind === "" || root.isPrivate(win.class, win.ending))
            return;
        const { folder, files } = own ?? { folder: "", files: [] };
        const isReplacedByItself = kind === "files" && folder !== "" && Object.values(others).some(w => w.kind === "files" && w.folder === folder);
        if (isReplacedByItself)
            return;
        root.list = [...root.list, Object.assign({}, win, {
            ending: "",
            title: "",
            app: kind === "files" ? "" : root.apps.desktopId(win.class),
            command: kind === "files" ? [`${Paths.modules}/files/open`, ...(folder === "" ? [] : [folder])] : files,
            folder: folder,
            shownFolder: Paths.shortenHome(folder)
        })].slice(-root.most);
    }

    function forget(pids: var): void {
        root.list = root.list.filter(w => !pids.includes(w.pid));
    }

    function open(): void {
        const win = root.last;
        if (!win) {
            notices.tell(Tr.tr("No closed window to open"), Tr.tr("Windows closed since you signed in are kept, the last %1.").arg(root.most), "dialog-information");
            return;
        }
        root.list = root.list.slice(0, -1);
        const name = root.nameOf(win);
        root.again.open([win], "--one", () => {
            if (root.again.error !== "")
                notices.tell(name, root.again.error, "dialog-warning");
        });
    }

    Notices {
        id: notices

        app: Tr.tr("Closed windows")
    }

    HelperProcess {
        id: reader

        script: "../../assets/window-work.sh"
        text: true
        limit: 5
    }

    Timer {
        id: titleRests

        interval: 500
        running: true
        onTriggered: root.look()
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "activewindowv2")
                root.inUse = event.data;
            else if (event.name !== "windowtitlev2" || root.inUse === "" || !event.data.startsWith(root.inUse))
                return;
            if (root.inUse === "" || root.work[root.inUse]?.kind === "program")
                titleRests.stop();
            else
                titleRests.restart();
        }
    }

    Connections {
        target: Hypr

        function onTold(topic: string, text: string): void {
            if (topic === "closed")
                root.remember(JSON.parse(text));
            else if (topic === "reopen")
                root.open();
        }
    }
}
