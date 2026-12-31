// SPDX-License-Identifier: GPL-3.0-or-later
// The list of windows behind Alt+Tab: order of use, the chosen one, keys. A style draws it and says how large its cards are.
// Same file in shell/profiles/services and prototype/profiles/services.
// New: looked at hypr/hyprland/switcher.lua, the quick tap; it changes the window without a list.
import QtQuick
import "rows.js" as Rows

QtObject {
    id: root

    property var wm: null
    property var multitasking: null

    readonly property var toplevels: root.wm?.toplevels ?? []
    property var lastUsedFirst: []
    property bool open: false
    property string screenName: ""
    property string chosen: ""
    property int chosenPlace: 0
    property bool moved: false
    property int direction: 1
    property bool altHeld: false
    property bool pointerMoved: false
    property var pointerStart: null

    readonly property var windows: root.open ? root.ordered(root.screenName) : []
    readonly property int index: root.placeOfChosen()

    signal picked(address: string, minimized: bool)
    signal dismissed
    signal stepped

    onToplevelsChanged: root.noteActive()
    onWindowsChanged: {
        if (!root.moved)
            root.chooseFirst();
        else
            root.choose(root.placeOfChosen());
    }

    function noteActive(): void {
        const active = root.open ? null : root.toplevels.find(w => w?.activated);
        if (active)
            root.noteUsed(String(active.address ?? ""));
    }

    function noteUsed(address: string): void {
        if (address === "" || address === root.lastUsedFirst[0])
            return;
        const alive = new Set(root.toplevels.map(w => String(w?.address ?? "")));
        root.lastUsedFirst = [address, ...root.lastUsedFirst.filter(a => a !== address && alive.has(a))];
    }

    function ordered(screenName: string): var {
        const desktop = Number(root.wm.activeWorkspaceFor?.(screenName) ?? root.wm.activeWorkspaceId);
        const onlyShown = root.multitasking?.get("altTabWindows") === "current";
        const nearness = w => {
            if (w.activated)
                return 0;
            if (w.isMinimized)
                return 3;
            const here = !w.monitor || !screenName || w.monitor === screenName;
            return here && Number(w.workspaceId) === desktop ? 1 : 2;
        };
        const last = at => at >= 0 ? at : Infinity;
        const compare = (a, b) => a < b ? -1 : a > b ? 1 : 0;
        return root.toplevels.filter(w => w && (!onlyShown || Number(w.workspaceId) === Number(root.wm.activeWorkspaceFor?.(w.monitor) ?? desktop))).map((w, at) => ({
                    window: w,
                    keys: [last(root.lastUsedFirst.indexOf(String(w.address ?? ""))), w.activated ? 0 : 1, last(Number(w.focusHistoryId ?? -1)), nearness(w), at]
                })).sort((a, b) => a.keys.reduce((found, key, i) => found || compare(key, b.keys[i]), 0)).map(e => e.window);
    }

    // cards: { spacing, room, header, preview, minWidth, maxWidth }. Gives [[{ address, win, flatIndex, cardWidth, cardHeight }]]
    function rows(cards: var): var {
        const entries = root.windows.map((w, i) => {
            const aspect = (Number(w.width) || 240) / (Number(w.height) || 150);
            return {
                address: String(w.address ?? `idx-${i}`),
                win: w,
                flatIndex: i,
                cardWidth: Math.max(cards.minWidth, Math.min(cards.maxWidth, cards.room, Math.round(cards.preview * aspect))),
                cardHeight: cards.header + cards.preview
            };
        });
        return Rows.wrap(entries, e => e.cardWidth, cards.spacing, cards.room);
    }

    function sizeOf(rows: var, spacing: real): size {
        const widths = rows.map(row => row.reduce((sum, e) => sum + e.cardWidth, (row.length - 1) * spacing));
        const height = rows.reduce((sum, row) => sum + row[0].cardHeight, Math.max(0, rows.length - 1) * spacing);
        return Qt.size(Math.max(0, ...widths), height);
    }

    function begin(screenName: string, direction: int, altHeld: bool): void {
        root.moved = false;
        root.direction = direction;
        root.altHeld = altHeld;
        root.pointerMoved = false;
        root.pointerStart = null;
        root.screenName = screenName;
        root.open = true;
        root.chooseFirst();
    }

    function end(screenName: string): void {
        if (!root.open || screenName !== root.screenName)
            return;
        root.open = false;
        root.altHeld = false;
        root.noteActive();
    }

    function indexOf(address: string): int {
        return address === "" ? -1 : root.windows.findIndex(w => String(w.address ?? "") === address);
    }

    function placeOfChosen(): int {
        const found = root.indexOf(root.chosen);
        return found >= 0 ? found : Math.max(0, Math.min(root.windows.length - 1, root.chosenPlace));
    }

    function isChosen(address: string, index: int): bool {
        return root.chosen !== "" && address !== "" ? root.chosen === address : root.index === index;
    }

    function choose(index: int): void {
        root.chosenPlace = Math.max(0, Math.min(root.windows.length - 1, index));
        root.chosen = String(root.windows[root.chosenPlace]?.address ?? "");
    }

    function chooseFirst(): void {
        root.choose(root.direction < 0 ? root.windows.length - 1 : 1);
    }

    function hover(index: int): void {
        if (!root.pointerMoved)
            return;
        root.moved = true;
        root.choose(index);
    }

    function pointerAt(x: real, y: real): void {
        if (root.pointerMoved)
            return;
        if (!root.pointerStart)
            root.pointerStart = { x, y };
        else
            root.pointerMoved = Math.abs(x - root.pointerStart.x) > 3 || Math.abs(y - root.pointerStart.y) > 3;
    }

    function stepTo(index: int): void {
        if (root.windows.length === 0)
            return;
        root.moved = true;
        root.choose(index);
        root.stepped();
    }

    function step(by: int, altHeld: bool): void {
        if (altHeld)
            root.altHeld = true;
        const count = root.windows.length;
        root.stepTo(((root.index + by) % count + count) % count);
    }

    function stepRow(by: int, rows: var): void {
        if (rows.length <= 1)
            return;
        const from = Math.max(0, rows.findIndex(row => row.some(e => e.flatIndex === root.index)));
        const column = Math.max(0, rows[from].findIndex(e => e.flatIndex === root.index));
        const to = rows[(from + by + rows.length) % rows.length];
        root.stepTo(to[Math.min(column, to.length - 1)].flatIndex);
    }

    function windowAt(address: string, index: int): var {
        return root.windows[root.indexOf(address)] ?? root.windows[index] ?? null;
    }

    function pick(address: string, index: int): void {
        root.altHeld = false;
        const found = root.windowAt(address, index);
        const to = String(found?.address ?? "");
        if (to === "") {
            root.dismissed();
            return;
        }
        root.picked(to, Boolean(found.isMinimized));
        root.noteUsed(to);
    }

    function commit(): void {
        root.pick(root.chosen, root.index);
    }

    function closeWindow(address: string, index: int): void {
        const found = String(root.windowAt(address, index)?.address ?? "");
        if (found === "")
            return;
        const last = root.windows.length <= 1;
        root.wm.closeWindow(found);
        if (last)
            root.dismissed();
    }

    function press(key: int, modifiers: int, repeated: bool, rows: var): bool {
        const alt = Boolean(modifiers & Qt.AltModifier);
        switch (key) {
        case Qt.Key_Alt:
        case Qt.Key_AltGr:
            root.altHeld = true;
            return true;
        case Qt.Key_Escape:
            root.dismissed();
            return true;
        case Qt.Key_Tab:
            root.step(modifiers & Qt.ShiftModifier ? -1 : 1, alt);
            return true;
        case Qt.Key_Backtab:
            root.step(-1, alt);
            return true;
        case Qt.Key_Right:
            root.step(1, false);
            return true;
        case Qt.Key_Left:
            root.step(-1, false);
            return true;
        case Qt.Key_Down:
            root.stepRow(1, rows);
            return true;
        case Qt.Key_Up:
            root.stepRow(-1, rows);
            return true;
        case Qt.Key_Home:
            root.stepTo(0);
            return true;
        case Qt.Key_End:
            root.stepTo(root.windows.length - 1);
            return true;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            if (!repeated)
                root.commit();
            return !repeated;
        case Qt.Key_Delete:
            if (!repeated)
                root.closeWindow(root.chosen, root.index);
            return !repeated;
        }
        return false;
    }

    function release(key: int, repeated: bool): bool {
        if ((key !== Qt.Key_Alt && key !== Qt.Key_AltGr) || repeated || !root.altHeld)
            return false;
        root.commit();
        return true;
    }
}
