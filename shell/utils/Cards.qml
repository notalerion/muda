// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at PrefersNonDefaultGPU in Quickshell's DesktopEntry (not read) and switcherooctl; the choice itself is modules/graphics
pragma Singleton

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.profiles.services
import qs.services

Singleton {
    id: root

    property var saving: null
    property var strong: null
    readonly property bool two: root.saving !== null && root.strong !== null
    readonly property var chosen: kept.values.programs
    property var seen: ({ id: "", on: "" })

    // Programs that `run` has more to say to than the card: games with their numbers (GameNumbers.qml)
    property var games: []

    readonly property string run: `${Paths.modules}/graphics/run`

    function look(): void {
        helper.call(["cards"], said => {
            root.saving = said.saving ?? null;
            root.strong = said.strong ?? null;
        }, null);
    }

    function withoutRun(command: var): var {
        const words = [...command];
        return String(words[0] ?? "").endsWith("/graphics/run") ? words.slice(words.indexOf("--") + 1) : words;
    }

    function wrap(id: string, command: var, how = "", numbered = false): var {
        const words = root.withoutRun(command);
        return root.two || numbered || root.games.includes(id) ? [root.run, ...(how ? [how] : []), id, "--", ...words] : words;
    }

    function wish(id: string): string {
        return root.chosen[id] ?? "program";
    }

    function choose(id: string, wish: string): void {
        helper.call(["choose", id, wish], null, null);
    }

    readonly property var choices: root.two ? [
        { value: "program", text: Tr.tr("Let the program decide") },
        { value: "saving", text: Tr.tr("Power saving (%1)").arg(root.saving.name) },
        { value: "strong", text: Tr.tr("High performance (%1)").arg(root.strong.name) }
    ] : []

    function lookWhere(id: string): void {
        root.seen = { id: "", on: "" };
        const pids = root.two ? Object.values(Hypr.windowFacts).filter(f => Starting.idOf(String(f.ipc?.class ?? "")) === id).map(f => String(f.ipc.pid)) : [];
        if (pids.length > 0)
            helper.call(["on", ...pids], said => root.seen = { id: id, on: said.on ?? "" }, null);
    }

    function where(id: string): string {
        const card = root.seen.id === id ? ({ saving: root.saving, strong: root.strong })[root.seen.on] ?? null : null;
        const next = Tr.tr("A change counts from the next start of the program.");
        return card ? `${Tr.tr("Runs on %1 now.").arg(card.name)} ${next}` : next;
    }

    Component.onCompleted: root.look()

    HelperProcess {
        id: helper

        script: `file://${Paths.modules}/graphics/graphics.py`
    }

    Kept {
        id: kept

        name: "graphics"
        standards: ({ programs: {} })
    }
}
