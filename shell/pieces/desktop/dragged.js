// SPDX-License-Identifier: GPL-3.0-or-later
// New: what a browser offers while one drags out of a page, read in the sources of Firefox (nsDragSessionSource.cpp,
// nsContentAreaDragDrop.cpp), Chromium (wayland_exchange_data_provider.cc) and Qt (qwaylanddataoffer.cpp)
.pragma library

const WHOLE_PICTURE = /^application\/octet-stream; *name="(.+\.(?:png|jpe?g|webp|gif|avif|bmp|tiff?))"$/i;
const DRAWN_ANEW = ["image/png", "image/jpeg", "image/webp"];
const NAME_IN_FIREFOX = "application/x-moz-file-promise-dest-filename";
const TAKEN_ADDRESS = /^(file|https?):/i;
const LONGEST_TITLE = 2000;

function pictures(formats) {
    return [...Array.from(formats).filter(f => WHOLE_PICTURE.test(f)), ...DRAWN_ANEW.filter(f => formats.includes(f))];
}

function isTaken(event) {
    if (pictures(event.formats).length > 0)
        return true;
    return event.hasUrls ? event.urls.some(u => TAKEN_ADDRESS.test(String(u))) : event.formats.includes("text/plain");
}

function addresses(event) {
    return event.hasUrls ? String(event.getDataAsString("text/uri-list")).split(/\r?\n/) : [];
}

function utf16(buffer) {
    const units = new Uint16Array(buffer.slice(0, Math.min(buffer.byteLength - buffer.byteLength % 2, LONGEST_TITLE * 2)));
    return Array.from(units, u => String.fromCharCode(u)).join("").replace(/^\ufeff/, "");
}

function nameOf(event, format) {
    const named = WHOLE_PICTURE.exec(format);
    if (named)
        return named[1].replace(/\\(.)/g, "$1");
    return event.formats.includes(NAME_IN_FIREFOX) ? utf16(event.getDataAsArrayBuffer(NAME_IN_FIREFOX)) : "";
}

function wordsWithin(event, most) {
    const words = event.getDataAsString("text/plain");
    return words.length <= most ? words : "";
}

function read(event, most) {
    const offered = pictures(event.formats);
    const url = addresses(event).find(a => /^https?:/i.test(a)) ?? "";
    const said = { kinds: Array.from(event.formats), name: "", url: url.trim(), title: "", text: "" };
    if (url !== "")
        said.title = utf16(event.getDataAsArrayBuffer("text/x-moz-url")).split(/\r?\n/)[1] ?? "";
    for (const format of offered) {
        const bytes = event.getDataAsArrayBuffer(format);
        if (bytes.byteLength > 0 && bytes.byteLength <= most) {
            said.name = nameOf(event, format);
            return { bytes, said };
        }
    }
    if (url === "" && offered.length === 0)
        said.text = wordsWithin(event, most);
    return { bytes: null, said };
}
