// SPDX-License-Identifier: GPL-3.0-or-later
// What a profile and a slot.json may say, and how one profile lies over another: text in, values out, an Error with
// the reason for the user. The contract is docs/SLOTS.md. `read(name, shippedOnly)` gives { text, fromUser }
// From: ProfileManager.qml
.pragma library

const PROFILE_KEYS = ["name", "extends", "mode", "tokens", "look", "slots"];
const SLOT_KEYS = ["impl", "tokens"];
const LOOK_GROUPS = ["colours", "accents", "fonts", "shape"];
const NOTHING = { extends: "", mode: "dark", tokens: {}, look: {}, slots: {} };

function must(holds, otherwise) {
    if (!holds)
        throw new Error(otherwise);
}

function isObject(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value);
}

function isSafeName(value) {
    return typeof value === "string" && /^[a-zA-Z0-9_-]+$/.test(value);
}

function parse(text, what) {
    let value;
    try {
        value = JSON.parse(text);
    } catch (e) {
        throw new Error(`invalid JSON in ${what}: ${e}`);
    }
    must(isObject(value), `${what} must be a JSON object`);
    return value;
}

function warnOfUnknown(value, known, where) {
    for (const key of Object.keys(value).filter(k => !known.includes(k)))
        console.warn(`[profiles] ignoring unknown key "${key}" in ${where}`);
}

function slotMeta(text, slot) {
    const where = `slots/${slot}/slot.json`;
    const usual = { scope: "perMonitor", mustMap: false, engineHosted: false, whenOpened: false };
    const said = parse(text, where);
    for (const key of Object.keys(said))
        must(key in usual, `unknown key "${key}" in ${where}`);
    const meta = Object.assign(usual, said);
    must(["perMonitor", "global"].includes(meta.scope), `invalid scope "${meta.scope}" in ${where}`);
    for (const key of ["mustMap", "engineHosted", "whenOpened"])
        must(typeof meta[key] === "boolean", `${key} must be boolean in ${where}`);
    return meta;
}

function slotEntry(entry, slot, profile) {
    const where = `${profile} slot "${slot}"`;
    must(isSafeName(slot), `${profile} has invalid slot name "${slot}"`);
    must(isObject(entry), `${where} must be a JSON object`);
    warnOfUnknown(entry, SLOT_KEYS, where);
    must(entry.impl === undefined || isSafeName(entry.impl), `${where} has invalid impl "${entry.impl}"`);
    must(entry.tokens === undefined || isObject(entry.tokens), `${where} tokens must be a JSON object`);
    return { impl: entry.impl, tokens: entry.tokens ?? {} };
}

function profile(text, name) {
    const where = `profile "${name}"`;
    const said = parse(text, where);
    warnOfUnknown(said, PROFILE_KEYS, where);
    must(said.name === undefined || typeof said.name === "string" && said.name !== "", `${where} "name" must be a non-empty string`);
    must(said.extends === undefined || isSafeName(said.extends), `${where} has invalid "extends" value "${said.extends}"`);
    must(said.mode === undefined || ["dark", "light"].includes(said.mode), `${where} has invalid "mode" "${said.mode}"`);
    for (const key of ["tokens", "slots"])
        must(said[key] === undefined || isObject(said[key]), `${where} "${key}" must be a JSON object`);
    const slots = {};
    for (const slot of Object.keys(said.slots ?? {}))
        slots[slot] = slotEntry(said.slots[slot], slot, where);
    return {
        name: said.name ?? name,
        extends: said.extends ?? "",
        mode: said.mode,
        tokens: said.tokens ?? {},
        look: isObject(said.look) ? said.look : {},
        slots: slots
    };
}

function lookOver(under, over) {
    const look = Object.assign({}, under, over);
    for (const group of LOOK_GROUPS)
        look[group] = Object.assign({}, under[group], isObject(over[group]) ? over[group] : {});
    return look;
}

function slotsOver(under, over) {
    const slots = Object.assign({}, under);
    for (const slot of Object.keys(over)) {
        const impl = over[slot].impl ?? under[slot]?.impl;
        const samePart = under[slot]?.impl === impl;
        slots[slot] = { impl: impl, tokens: Object.assign({}, samePart ? under[slot]?.tokens : {}, over[slot].tokens) };
    }
    return slots;
}

function over(under, own) {
    return {
        name: own.name,
        extends: own.extends,
        mode: own.mode ?? under.mode,
        tokens: Object.assign({}, under.tokens, own.tokens),
        look: lookOver(under.look, own.look),
        slots: slotsOver(under.slots, own.slots)
    };
}

function withParents(name, read, shippedOnly = false, chain = []) {
    const link = shippedOnly ? `${name} (shipped)` : name;
    must(!chain.includes(link), `profile inheritance cycle: ${[...chain, link].join(" -> ")}`);
    const found = read(name, shippedOnly);
    const own = profile(found.text, name);
    if (own.extends === "")
        return over(NOTHING, own);
    const parent = shipped => withParents(own.extends, read, shipped, [...chain, link]);
    const usersOwnExtendsOurs = found.fromUser && own.extends === name;
    if (shippedOnly || found.fromUser)
        return over(parent(shippedOnly || usersOwnExtendsOurs), own);
    const evenWithABrokenOneOfTheUser = orElse(() => parent(false), () => parent(true));
    return over(evenWithABrokenOneOfTheUser, own);
}

function orElse(first, second) {
    try {
        return first();
    } catch (e) {
        return second();
    }
}

function complete(name, read) {
    const own = withParents(name, read);
    if (name === "default")
        return own;
    const gaps = orElse(() => withParents("default", read), () => withParents("default", read, true));
    return Object.assign(own, { look: lookOver(gaps.look, own.look), slots: Object.assign({}, gaps.slots, own.slots) });
}
