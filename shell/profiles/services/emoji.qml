// SPDX-License-Identifier: GPL-3.0-or-later
// Emoji, symbols and kaomoji: Unicode's data in the user's language (emoji/, made by tools/emoji-data).
// Read when the panel opens, forgotten when it closes.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property string locale: "en_US"
    // [{ name, items: [[text, name, words]] }]
    property var emoji: []
    property var symbols: []
    readonly property var kaomoji: [
        { name: "Happy", items: root.faces(["(❁´◡`❁)", "(●'◡'●)", "╰(*°▽°*)╯", "☆*: .｡. o(≧▽≦)o .｡.:*☆", "(*^_^*)", "(^///^)", "(^_^)", "ヾ(≧▽≦*)o", "(☞ﾟヮﾟ)☞", "\\(^o^)/", "(づ｡◕‿‿◕｡)づ", "^_^", ":-)", ":D"]) },
        { name: "Greeting", items: root.faces(["(^_^)/", "(｡･∀･)ﾉﾞ", "ヾ(•ω•`)o", "( ´･･)ﾉ(._.`)", "ヾ(￣▽￣) Bye~Bye~", "o/", "(⌒.−)＝★"]) },
        { name: "Love", items: root.faces(["(づ￣ 3￣)づ", "♡(˃͈ દ ˂͈ ༶ )", "(´▽`ʃ♡ƪ)", "(*￣3￣)╭", "<3", "(〃￣︶￣)人(￣︶￣〃)", "(✿◡‿◡)"]) },
        { name: "Sad", items: root.faces(["(┬┬﹏┬┬)", "(╥_╥)", "(T_T)", "o(╥﹏╥)o", "( ˘︹˘ )", ":'(", ":-(", "(ಥ _ ಥ)"]) },
        { name: "Angry", items: root.faces(["(╯°□°）╯︵ ┻━┻", "(ノಠ益ಠ)ノ彡┻━┻", "(¬_¬\")", "ಠ_ಠ", "╚(•⌂•)╝", ">:(", "(* ￣︿￣)"]) },
        { name: "Surprised", items: root.faces(["(⊙_⊙)", "w(ﾟДﾟ)w", "Σ(っ °Д °;)っ", "(°ロ°)", "o_O", ":O", "(・∀・(・∀・(・∀・*)"]) },
        { name: "Whatever", items: root.faces(["¯\\_(ツ)_/¯", "┬─┬ ノ( ゜-゜ノ)", "( ͡° ͜ʖ ͡°)", "(￣_￣|||)", "( •_•)>⌐■-■", "(⌐■_■)", "ʕ•ᴥ•ʔ", "(=^･ω･^=)", ";-)", ":-P"]) }
    ]
    // The last 36, newest first
    property var recent: []

    function faces(list: var): var {
        return list.map(f => [f, "", ""]);
    }

    function load(): void {
        data.path = Qt.resolvedUrl(`emoji/${root.languages.includes(root.language) ? root.language : "en"}.json`).toString().replace(/^file:\/\//, "");
    }

    function forget(): void {
        root.emoji = [];
        root.symbols = [];
        data.path = "";
    }

    readonly property string language: root.locale.split(/[_-]/)[0]
    readonly property var languages: ["en", "es", "pt"]

    function plain(text: string): string {
        return text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    }

    // Every word must begin a word of the name or its keywords; by name first
    function search(text: string): var {
        const words = root.plain(text).split(/\s+/).filter(Boolean);
        if (words.length === 0)
            return [];
        const named = [], other = [];
        for (const group of [...root.emoji, ...root.symbols]) {
            for (const item of group.items) {
                const name = ` ${root.plain(item[1])}`;
                if (words.every(w => name.includes(` ${w}`)))
                    named.push(item);
                else if (words.every(w => `${name} ${root.plain(item[2])}`.includes(` ${w}`)))
                    other.push(item);
            }
        }
        return named.concat(other).slice(0, 160);
    }

    // What a panel shows, as lines of a list: { title } or { items }. tab: "emoji", "kaomoji" or "symbols"
    function lines(tab: string, query: string, columns: int): var {
        const groups = query.trim() !== "" ? [{ name: "", items: root.search(query) }]
            : tab === "kaomoji" ? root.kaomoji
            : [...(tab === "emoji" && root.recent.length > 0 ? [{ name: "Recently used", items: root.recent }] : []), ...(tab === "symbols" ? root.symbols : root.emoji)];
        const out = [];
        for (const group of groups) {
            if (group.name)
                out.push({ title: group.name, items: [] });
            for (let i = 0; i < group.items.length; i += columns)
                out.push({ title: "", items: group.items.slice(i, i + columns) });
        }
        return out;
    }

    // From one place { line, at } to the next one; the titles are passed over
    function moved(lines: var, place: var, dx: int, dy: int): var {
        let line = place.line, at = place.at + dx;
        const beside = by => {
            let n = line + by;
            while (n >= 0 && n < lines.length && lines[n].items.length === 0)
                n += by;
            return n >= 0 && n < lines.length ? n : -1;
        };
        if (dy !== 0 || at < 0 || at >= (lines[line]?.items.length ?? 0)) {
            const next = beside(dy !== 0 ? dy : dx);
            if (next < 0)
                return place;
            line = next;
            at = dy !== 0 ? Math.min(place.at, lines[next].items.length - 1) : dx > 0 ? 0 : lines[next].items.length - 1;
        }
        return { line: line, at: at };
    }

    readonly property bool busy: writer.running

    // Into the window that has the keyboard once the panel has let it go
    function write(item: var): void {
        root.recent = [item, ...root.recent.filter(r => r[0] !== item[0])].slice(0, 36);
        kept.setText(JSON.stringify(root.recent));
        writer.queue = [...writer.queue, item[0]];
        writer.next();
    }

    // wtype types it. Without that program: over the clipboard, pasted by Ctrl+V
    Process {
        id: writer

        property var queue: []

        function next(): void {
            if (writer.running || writer.queue.length === 0)
                return;
            const text = writer.queue[0];
            writer.queue = writer.queue.slice(1);
            writer.command = ["sh", "-c", 'sleep 0.15; if command -v wtype >/dev/null; then exec wtype -- "$1"; fi; printf %s "$1" | wl-copy >/dev/null 2>&1; exec hyprctl dispatch \'hl.dsp.send_shortcut({ mods = "CTRL", key = "V", window = "activewindow" })\'', "sh", text];
            writer.running = true;
        }

        onExited: writer.next() // qmllint disable signal-handler-parameters
    }

    FileView {
        id: data

        printErrors: false
        onLoaded: {
            try {
                const read = JSON.parse(text());
                root.emoji = read.emoji;
                root.symbols = read.symbols;
            } catch (e) {}
        }
    }

    FileView {
        id: kept

        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/emoji.json`
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const read = JSON.parse(text());
                if (Array.isArray(read))
                    root.recent = read.filter(r => Array.isArray(r) && typeof r[0] === "string");
            } catch (e) {}
        }
    }
}
