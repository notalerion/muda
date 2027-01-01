// SPDX-License-Identifier: GPL-3.0-or-later
// From: apps.qml. Which program has the name and picture that a style gives to a job; modules/apps/identity.lua has the same rule for title bars
.pragma library

const SETTINGS = "muda-settings";
const isText = v => typeof v === "string";
const isNames = v => Array.isArray(v) && v.every(isText);
const FITS = { name: isText, icon: isText, desktopIds: isNames, wmClasses: isNames, preserveOriginal: v => typeof v === "boolean" };
const BARE = { name: "", icon: "", desktopIds: [], wmClasses: [], preserveOriginal: false };

function keyOf(id) {
    return String(id ?? "").trim().toLowerCase().replace(/\.desktop$/, "");
}

function stemOf(id) {
    const key = keyOf(id);
    return key.slice(key.lastIndexOf(".") + 1);
}

function saidOf(file) {
    return file?.format === 1 ? Object.entries(file.roles ?? {}).filter(([, said]) => said && typeof said === "object") : [];
}

function laidOver(roles, file) {
    return saidOf(file).reduce((all, [role, said]) => {
        const fitting = Object.keys(FITS).filter(name => FITS[name](said[name])).map(name => ({ [name]: said[name] }));
        return Object.assign({}, all, { [role]: Object.assign({}, all[role] ?? BARE, ...fitting) });
    }, roles);
}

function chosenFirst(roles, file) {
    return saidOf(file).filter(([role, said]) => said.app && roles[role]).reduce((all, [role, said]) => {
        const others = all[role].desktopIds.filter(id => keyOf(id) !== keyOf(said.app));
        return Object.assign({}, all, { [role]: Object.assign({}, all[role], { desktopIds: [String(said.app), ...others] }) });
    }, roles);
}

function wearersOf(role, spec, isInstalled) {
    const ids = spec.desktopIds.map(keyOf).filter(Boolean);
    const first = ids.find(id => role === "settings" && id === SETTINGS || isInstalled(id)) ?? ids[0] ?? "";
    const firstNames = [first, stemOf(first)];
    const otherNames = ids.concat(ids.map(stemOf)).filter(name => !firstNames.includes(name));
    return Object.assign({ role, first, firstNames, otherNames }, spec);
}

function tableOf(roles, isInstalled) {
    const all = Object.keys(roles).map(role => wearersOf(role, roles[role], isInstalled));
    const by = namesOf => [].concat(...all.map(worn => namesOf(worn).map(keyOf).filter(Boolean).map(key => [key, worn])));
    return {
        roles: new Map(all.map(worn => [worn.role, worn])),
        ids: new Map(by(worn => worn.desktopIds)),
        names: new Map([...by(worn => [worn.role]), ...by(worn => worn.wmClasses)])
    };
}

function wears(worn, name, entryId) {
    const names = [name, entryId];
    const isOurs = name.startsWith("muda-");
    return isOurs || name === keyOf(worn.role) || names.some(n => worn.firstNames.includes(n)) || !names.some(n => worn.otherNames.includes(n));
}

function roleOf(table, asked, entryId) {
    const [name, id] = [keyOf(asked), keyOf(entryId)];
    const worn = table.ids.get(name) ?? table.ids.get(id) ?? table.names.get(name);
    return worn && !worn.preserveOriginal && wears(worn, name, id) ? worn : null;
}

function titleOf(title, names, shown) {
    const low = title.toLowerCase();
    const known = names.map(n => n.trim().toLowerCase()).filter(n => n.length >= 3);
    const last = known.find(n => low === n || [" — ", " – ", " - "].some(between => low.endsWith(between + n)));
    return last === undefined ? title : title.slice(0, title.length - last.length) + shown;
}
