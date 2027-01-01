// SPDX-License-Identifier: GPL-3.0-or-later
// Pages of our Settings for the search of every style. A page has the name that the style in use gives it.
import QtQuick
import qs.modules.nexus
import qs.pieces

QtObject {
    id: root

    readonly property var table: SettingsKit.kit?.table ?? null
    readonly property var all: {
        const own = root.table?.own ?? [];
        const named = [...PageRegistry.also, ...PageRegistry.inner].filter(e => e.words);
        const rest = own.filter(p => p.words && !p.leads && !PageRegistry.entry(p.name));
        return [...PageRegistry.pages, ...named, ...rest].filter(e => !own.some(p => p.leads && p.name === e.name));
    }

    // The page a name leads to in this style, null for none: { page, name, icon, words }
    function pageOf(key: string): var {
        const index = WindowFactory.findPage(key);
        const own = root.table?.page(index) ?? null;
        const inner = WindowFactory.innerPage(key);
        if (inner)
            return { page: key, name: inner.label, icon: own?.icon ?? PageRegistry.top(key).icon, words: "" };
        if (own)
            return { page: own.name, name: own.label, icon: own.icon ?? "", words: "" };
        const page = PageRegistry.pages[index];
        return page && !page.underConstruction && !root.table?.whole ? { page: page.name, name: page.label, icon: page.icon, words: page.description } : null;
    }

    // Every typed word must begin a word of the page. Those with the words in their name come first.
    // Several names can lead to one page: it is shown once
    function search(query: string): var {
        if (query.replace(/\s/g, "").length < 2)
            return [];
        const all = root.all.map(e => ({ page: root.pageOf(e.name), words: e.words ?? "" })).filter(e => e.page);
        const found = Find.findBeginning(all, query, e => `${e.page.name} ${e.page.words} ${e.words}`);
        const named = new Set(Find.findBeginning(found, query, e => e.page.name));
        const pages = new Map([...named, ...found].map(e => [e.page.name, e.page]));
        return [...pages.values()].map(p => ({ id: "muda-settings", page: p.page, name: p.name, icon: p.icon }));
    }
}
