// SPDX-License-Identifier: GPL-3.0-or-later
// What a file from another computer may say, checked value by value: only what is known here comes through (moveIn.qml).
// New: looked at setups.qml, taskbar.qml (fits) and the widget.json files, which already say what is allowed
.pragma library

const PARTS = ["widgets", "wallpaper", "colours", "pointer", "taskbar"];
const KEY = /^((CTRL|SUPER|ALT|SHIFT) \+ )*([A-Za-z0-9_]{1,30}|code:\d{1,3})$/;
const PRIVATE = { calendar: ["source"], hexyear: ["user"] };

function words(value, most) {
    return String(value ?? "").replace(/[\u0000-\u001f\u007f\u2028-\u202e\u2066-\u2069]/g, " ").trim().slice(0, most);
}

function isText(value, rule) {
    return typeof value === "string" && rule.test(value);
}

function isObject(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value);
}

// The engine has no Object.fromEntries
function keysOf(from, wanted) {
    return Object.keys(from).filter(wanted).reduce((out, key) => Object.assign(out, { [key]: from[key] }), {});
}

function simple(value, depth) {
    if (typeof value === "boolean" || typeof value === "number" && isFinite(value))
        return value;
    if (typeof value === "string")
        return /^[#\w .:-]{0,60}$/.test(value) ? value : undefined;
    if (depth <= 0 || value === null || typeof value !== "object")
        return undefined;
    if (Array.isArray(value))
        return value.slice(0, 40).map(v => simple(v, depth - 1)).filter(v => v !== undefined);
    const out = {};
    for (const key of Object.keys(value).slice(0, 60)) {
        const own = simple(value[key], depth - 1);
        if (/^[\w.:-]{1,60}$/.test(key) && key !== "__proto__" && own !== undefined)
            out[key] = own;
    }
    return out;
}

function setting(rule, value, id) {
    if (rule.type === "choice")
        return rule.choices.some(c => c.value === value) ? value : undefined;
    if (rule.type === "bool")
        return typeof value === "boolean" ? value : undefined;
    if (rule.type !== "text" || typeof value !== "string" || value.length > 300 || (PRIVATE[id] ?? []).includes(rule.key))
        return undefined;
    if (rule.key === "feed")
        return /^https:\/\/[^\s"'<>`\\]+$/.test(value) ? value : undefined;
    return /^\/|:\/\//.test(value) && id !== "command" ? undefined : words(value, 300);
}

function widget(item, catalog) {
    const known = isObject(item) ? catalog.find(w => w.id === item.id && !w.user) : null;
    const key = String(item?.key);
    if (!known || !/^[\w.-]{1,80}$/.test(key))
        return null;
    const settings = {};
    for (const rule of known.settings ?? []) {
        const value = setting(rule, item.settings?.[rule.key], item.id);
        if (value !== undefined)
            settings[rule.key] = value;
    }
    const out = { key, id: item.id, size: known.sizes.includes(item.size) ? item.size : known.sizes[0], settings, board: item.board === true, desktop: null };
    if (isObject(item.desktop) && typeof item.desktop.screen === "string" && Number.isFinite(item.desktop.x) && Number.isFinite(item.desktop.y))
        out.desktop = simple(item.desktop, 4);
    if (isText(item.of, /^[\w-]{1,40}$/))
        out.of = item.of;
    return out;
}

function setup(raw, known) {
    const left = [], commands = [], kept = {};
    if (!isObject(raw) || !isObject(raw.kept) || !/^[A-Za-z0-9-]{1,40}$/.test(raw.id) || words(raw.name, 40) === "")
        return null;
    const from = raw.kept;
    if (Array.isArray(from.widgets)) {
        kept.widgets = [];
        for (const item of from.widgets.slice(0, 200)) {
            const own = widget(item, known.catalog);
            if (!own || kept.widgets.some(w => w.key === own.key)) {
                left.push(words(item?.id, 40) || "?");
            } else if (own.id === "command") {
                if (own.settings.command)
                    commands.push({ key: own.key, command: own.settings.command });
                kept.widgets.push(own);
            } else {
                kept.widgets.push(own);
            }
        }
    }
    if (isObject(from.wallpaper))
        kept.wallpaper = { all: isText(from.wallpaper.all, /^pictures\/\d{1,3}\.[a-z0-9]{1,5}$/) ? from.wallpaper.all : "", screens: {} };
    if (isObject(from.colours) && isObject(from.colours.accent)) {
        const accent = simple(from.colours.accent, 4);
        if (accent.accent !== undefined && !isText(accent.accent, /^(#[0-9a-f]{6})?$/i))
            accent.accent = "";
        kept.colours = { mode: from.colours.mode === "light" ? "light" : "dark", accent };
        if (Array.isArray(from.colours.scheme) && from.colours.scheme.length === 2 && from.colours.scheme.every(s => isText(s, /^[\w-]{1,40}$/)))
            kept.colours.scheme = from.colours.scheme;
    }
    if (isObject(from.pointer)) {
        const theme = String(from.pointer.theme ?? "");
        if (theme !== "" && !known.pointers.includes(theme))
            left.push(words(theme, 60));
        else if (Number(from.pointer.size) >= 12 && Number(from.pointer.size) <= 256)
            kept.pointer = { theme, size: Math.round(Number(from.pointer.size)) };
    }
    if (isObject(from.taskbar)) {
        kept.taskbar = {};
        for (const key of Object.keys(from.taskbar)) {
            if (known.ofThisPc.includes(key) || key === "startFile")
                continue;
            if (known.fits(key, from.taskbar[key]))
                kept.taskbar[key] = from.taskbar[key];
            else
                left.push(words(key, 40));
        }
    }
    return { setup: { id: String(raw.id), name: words(raw.name, 40), parts: PARTS.filter(p => Array.isArray(raw.parts) && raw.parts.includes(p)), kept }, left, commands };
}

function setups(raw, known) {
    const out = { list: [], left: [], commands: [] };
    for (const one of Array.isArray(raw) ? raw.slice(0, 50) : []) {
        const own = setup(one, known);
        if (!own || out.list.some(s => s.id === own.setup.id))
            continue;
        out.list.push(own.setup);
        out.left.push(...own.left);
        out.commands.push(...own.commands.map(c => Object.assign({ setup: own.setup.id }, c)));
    }
    return out;
}

function worn(raw, list) {
    const out = {};
    for (const style of Object.keys(isObject(raw) ? raw : {})) {
        if (/^[\w-]{1,40}$/.test(style) && list.some(s => s.id === raw[style]))
            out[style] = raw[style];
    }
    return out;
}

function withoutCommands(list, allowed) {
    return list.map(s => Object.assign({}, s, {
        kept: Object.assign({}, s.kept, s.kept.widgets ? { widgets: s.kept.widgets.filter(w => w.id !== "command" || !w.settings.command || allowed.includes(`${s.id}/${w.key}`)) } : {})
    }));
}

function withPictures(list, paths) {
    return list.map(s => s.kept.wallpaper ? Object.assign({}, s, { kept: Object.assign({}, s.kept, { wallpaper: { all: paths[s.kept.wallpaper.all] ?? "", screens: {} } }) }) : s);
}

function pins(raw) {
    return Array.isArray(raw) ? raw.filter(p => isText(p, /^[\w.@+ -]{1,200}$/)).slice(0, 200) : [];
}

function movesWithoutLoss(wishes, list, own, sort, hasUnnamedUse) {
    const holder = id => list.find(e => e.id !== id && e.key !== "" && sort(e.key) === sort(wishes[id]));
    let ids = Object.keys(wishes).filter(id => !(id in own));
    for (let before = -1; before !== ids.length;) {
        before = ids.length;
        ids = ids.filter(id => wishes[id] === "" || !hasUnnamedUse(wishes[id]) && (!holder(id) || ids.includes(holder(id).id)));
    }
    return { ids, holder };
}

function shortcuts(raw, list, own, sort, hasUnnamedUse) {
    const left = [], wishes = {};
    for (const id of Object.keys(isObject(raw) ? raw : {}).slice(0, 500)) {
        const key = raw[id];
        const mine = list.find(e => e.id === id);
        if (!mine || typeof key !== "string" || key !== "" && !KEY.test(key))
            left.push(words(id, 60));
        else if (sort(mine.key) !== sort(key))
            wishes[id] = key;
    }
    const { ids, holder } = movesWithoutLoss(wishes, list, own, sort, hasUnnamedUse);
    const asked = Object.keys(wishes).filter(id => !ids.includes(id)).map(id => {
        const mine = list.find(e => e.id === id);
        const other = wishes[id] === "" ? null : holder(id);
        return { id, key: wishes[id], there: mine.text, here: other?.text ?? "", loses: other?.id ?? "", hereKey: mine.key, chosen: id in own };
    });
    return { free: keysOf(wishes, id => ids.includes(id)), asked, left };
}

function programs(raw) {
    return (Array.isArray(raw) ? raw : []).filter(p => isObject(p) && isText(p.id, /^[\w.@+-]{1,128}$/) && ["here", "store", "missing"].includes(p.state)).slice(0, 500).map(p => ({ id: p.id, state: p.state }));
}

function toSave(list, ownPicture, ofThisPc) {
    const pictures = {};
    const place = path => {
        const ending = /\.(jpe?g|png|webp|avif|jxl|gif|mp4|webm|mkv|mov)$/i.exec(path)?.[1].toLowerCase();
        if (!path || !ending || ownPicture(path) === "")
            return "";
        const there = Object.keys(pictures).find(name => pictures[name] === path);
        const name = there ?? `pictures/${Object.keys(pictures).length}.${ending}`;
        pictures[name] = path;
        return name;
    };
    const setups = list.map(s => {
        const kept = Object.assign({}, s.kept);
        if (kept.wallpaper)
            kept.wallpaper = { all: place(kept.wallpaper.all), screens: {} };
        if (kept.taskbar)
            kept.taskbar = keysOf(kept.taskbar, key => !ofThisPc.includes(key) && key !== "startFile");
        if (kept.widgets)
            kept.widgets = kept.widgets.map(w => Object.assign({}, w, { settings: keysOf(w.settings ?? {}, key => key !== "folder" && !(PRIVATE[w.id] ?? []).includes(key)) }));
        return { id: s.id, name: s.name, parts: s.parts, kept };
    });
    return { setups, pictures };
}
