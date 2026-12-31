// SPDX-License-Identifier: GPL-3.0-or-later
// Keyboard layouts: which there are, which one is in use, switch, add and remove (layouts.py).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.services

Scope {
    id: root

    // In use: { layout, variant, name, mark ("ENG"), language ("English") }
    property var list: []
    property int current: 0
    readonly property var active: root.list[root.current] ?? null
    // Every layout there is: { layout, variant, name, lang }; after load()
    property var all: []
    readonly property bool full: root.list.length >= 4 // XKB takes four
    property string error: ""

    property var chosen: []
    // Keyboards with a layout of their own (deviceKeys): theirs is not the one of the system
    property var apart: []

    onApartChanged: root.read()

    function step(by: int): void {
        if (root.list.length > 1)
            root.use((root.current + by + root.list.length) % root.list.length);
    }

    function use(index: int): void {
        if (index < 0 || index >= root.list.length)
            return;
        root.current = index;
        Hypr.extras.message(`switchxkblayout all ${index}`);
    }

    function load(): void {
        if (root.all.length === 0 && !lister.busy)
            lister.call(["list"], said => {
                root.error = said.ok ? root.error : said.error;
                root.all = said.all ?? [];
            });
    }

    function has(layout: string, variant: string): bool {
        return root.chosen.some(c => c.layout === layout && c.variant === variant);
    }

    function add(layout: string, variant: string): void {
        if (!root.full && !root.has(layout, variant))
            root.save([...root.chosen, { layout: layout, variant: variant }]);
    }

    function remove(index: int): void {
        if (root.chosen.length > 1)
            root.save(root.chosen.filter((c, i) => i !== index));
    }

    // Up in the list: the first one is the layout after login
    function first(index: int): void {
        root.save([root.chosen[index], ...root.chosen.filter((c, i) => i !== index)]);
    }

    function save(next: var): void {
        if (saver.busy)
            return;
        saver.call(["set", ...next.map(c => `${c.layout}:${c.variant}`)], said => {
            root.error = said.error ?? "";
            root.read();
        });
    }

    // Three letters of the language's own name, as Windows writes them: ENG, ESP, POR
    function describe(layout: string, variant: string): var {
        const known = root.all.find(e => e.layout === layout && e.variant === variant);
        const lang = known?.lang || ({ us: "en", gb: "en", latam: "es", br: "pt" })[layout] || layout;
        const locale = Qt.locale(lang);
        const own = locale.name === "C" ? "" : locale.nativeLanguageName.replace(/ de España$/, "").replace(/^(American|British) /, "");
        return {
            layout: layout,
            variant: variant,
            name: known?.name ?? layout.toUpperCase(),
            language: own ? own[0].toUpperCase() + own.slice(1) : (known?.name ?? layout.toUpperCase()),
            mark: (own || lang).slice(0, 3).toUpperCase()
        };
    }

    function build(): void {
        root.list = root.chosen.map(c => root.describe(c.layout, c.variant));
    }

    onAllChanged: root.build()
    onChosenChanged: root.build()

    function read(): void {
        Hypr.extras.batchRequest(["j/devices"], said => {
            const every = said.keyboards ?? [];
            const usual = every.filter(k => !root.apart.includes(k.name));
            const boards = usual.length > 0 ? usual : every;
            const board = boards.find(k => k.main) ?? boards[0];
            if (!board)
                return;
            const variants = String(board.variant ?? "").split(",");
            const next = String(board.layout ?? "").split(",").filter(Boolean).map((l, i) => ({ layout: l.trim(), variant: (variants[i] ?? "").trim() }));
            if (JSON.stringify(next) !== JSON.stringify(root.chosen))
                root.chosen = next;
            root.current = Math.max(0, Number(board.active_layout_index ?? 0));
            if (next.length > 1)
                root.load();
        });
    }

    Component.onCompleted: root.read()

    HelperProcess {
        id: lister

        script: "layouts.py"
    }

    HelperProcess {
        id: saver

        script: "layouts.py"
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "activelayout" || event.name === "configreloaded")
                soon.restart();
        }
    }

    // One event for every keyboard
    Timer {
        id: soon

        interval: 60
        onTriggered: root.read()
    }
}
