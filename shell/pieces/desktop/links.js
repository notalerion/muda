// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at places.js and run.py, neither takes a link apart
.pragma library

const SAME = new Map([["callto", "tel"], ["sip", "tel"], ["smsto", "sms"], ["webcals", "webcal"]]);
const WITH_ADDRESS = ["mailto", "tel", "sms"];

function kind(scheme) {
    return SAME.get(scheme) ?? scheme;
}

function plain(text) {
    try {
        return decodeURIComponent(text).replace(/[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u2028-\u202e\u2060-\u2069\ufeff]/g, "");
    } catch (e) {
        return text;
    }
}

function addressOrWholeLink(link) {
    const at = link.indexOf(":");
    if (!WITH_ADDRESS.includes(kind(link.slice(0, at))))
        return link;
    const own = plain(link.slice(at + 1).replace(/[?;].*$/, ""));
    const inQuery = /[?&]to=([^&]*)/i.exec(link);
    return own || (inQuery ? plain(inQuery[1]) : "");
}
