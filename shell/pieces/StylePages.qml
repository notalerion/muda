// SPDX-License-Identifier: GPL-3.0-or-later
// From: settings/pages/PageTable.qml of windows and nothing, where each had its own
// The pages of Settings in a style, numbers from 1000 on. What it leaves out of `list` comes from PageRegistry.qml of the shell.
// file: a page of its own, in `folder`; shared: a page of the shell other than the one of that name; means: names asked for and
// the name they have here; instead: the same for a page of the shell that is open when the style comes; leads: only leads on to
// other pages, so the search of Start leaves it out; chosen: about one thing that is chosen on the page before; titled: the page
// says its title itself
import QtQuick

QtObject {
    id: root

    property var kit: null
    property string folder
    property var list: []
    property var means: ({})
    property var instead: ({})
    property int homePage: -1

    readonly property var registry: root.kit?.registry ?? null
    readonly property var own: root.list.map(p => {
        const known = root.registry?.entry(p.name);
        const page = root.registry?.target(p.name);
        return Object.assign({
            label: known?.label ?? page?.label ?? "",
            category: page?.category ?? "",
            description: page?.description ?? root.registry?.top(p.name)?.label ?? ""
        }, p.file ? {} : { shared: page?.file ?? "" }, known?.chosen ? { shared: known.file } : {}, p, {
            words: [known?.words, p.words].filter(Boolean).join(" ")
        });
    })

    function tr(text: string): string {
        return root.kit?.tr(text) ?? text;
    }

    function page(idx: int): var {
        return root.own.find(p => p.index === idx) ?? null;
    }

    function pageUrl(idx: int): string {
        const file = root.page(idx)?.file;
        return file ? `${root.folder}/${file}` : "";
    }

    function named(name: string): var {
        const wanted = root.means[name] ?? name;
        const p = root.list.find(p => p.name === wanted);
        const next = p ? "" : root.registry?.entry(wanted)?.at ?? "";
        const there = next ? root.named(next) : null;
        return p ?? (there?.shared ? null : there);
    }

    function pageIndex(name: string): int {
        return root.named(name)?.index ?? -1;
    }

    function pageTitle(idx: int, usual = ""): string {
        const p = root.page(idx);
        return p?.titled && usual ? usual : p?.label ?? usual;
    }

    function replacement(idx: int): int {
        const name = root.registry?.pages[idx]?.name ?? "";
        const p = root.named(root.instead[name] ?? name);
        return !p || p.shared && p.name === name ? -1 : p.index;
    }
}
