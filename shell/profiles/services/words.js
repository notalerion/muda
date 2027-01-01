// SPDX-License-Identifier: GPL-3.0-only
// From: https://github.com/end-4/dots-hyprland (NotificationUtils.qml, processNotificationBody)
.pragma library

const names = { amp: "&", lt: "<", gt: ">", quot: "\"", apos: "'", nbsp: " " };

function letter(all, word) {
    const low = word.toLowerCase();
    if (names[low])
        return names[low];
    const code = low.startsWith("#x") ? parseInt(low.slice(2), 16) : low.startsWith("#") ? parseInt(low.slice(1), 10) : 0;
    return code > 0 && code <= 0x10ffff ? String.fromCodePoint(code) : all;
}

function plain(body) {
    return body.replace(/<br\s*\/?>/gi, "\n").replace(/<\/?[a-zA-Z][^<>]*>/g, "").replace(/&(#x[0-9a-fA-F]+|#\d+|[a-zA-Z]+);/g, letter).trim();
}

function withoutSite(body, appName) {
    const parts = body.split("\n\n");
    return parts.length > 1 && parts[0].startsWith("<a") && /brave|chrome|chromium|vivaldi|opera|edge/i.test(appName) ? parts.slice(1).join("\n\n") : body;
}

function rich(body, appName) {
    return withoutSite(body, appName).replace(/\s*<img\b[^>]*>/gi, "")
        .replace(/&(?!(?:amp|lt|gt|quot|apos|#\d{1,6});)/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;")
        .replace(/&lt;(\/?[biu])&gt;/gi, "<$1>")
        .replace(/&lt;br\s*\/?&gt;/gi, "<br>")
        .replace(/&lt;a\s+href=(["'])((?:https?|mailto):[^"'\s]*)\1[^"']*?&gt;([\s\S]*?)&lt;\/a&gt;/gi, '<a href="$2">$3</a>')
        .replace(/\n/g, "<br>");
}

function firstLink(body) {
    const marked = /<a\s+href=(["'])((?:https?|mailto):[^"'\s<>]+)\1/i.exec(body);
    if (marked)
        return plain(marked[2]);
    const bare = /\bhttps?:\/\/[^\s<>"']+/i.exec(plain(body));
    if (!bare)
        return "";
    const link = bare[0].replace(/[.,;:!?]+$/, "");
    return link.includes("(") ? link : link.replace(/[)\]]+$/, "");
}

const saysCode = /(?:^|[^a-zà-ÿ])(?:[a-zà-ÿ]*codes?|c[oó]digos?|codice|otp|pin|2fa|tokens?|verif[a-zà-ÿ]*|password|passwort|kennwort|clave|contraseña|senha)(?![a-zà-ÿ])/i;
const looksLikeCode = /(?:^|[^\w.,\/])(?:\d{3}[ -]\d{3}|(?=[A-Z-]*\d)[A-Z\d][A-Z\d-]{3,9})(?![\w:\/]|[.,]\d)/;

function bringsCode(words) {
    return saysCode.test(words) && looksLikeCode.test(words);
}
