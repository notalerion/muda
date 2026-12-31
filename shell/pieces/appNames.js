// SPDX-License-Identifier: GPL-3.0-or-later
.pragma library

// The ways to write the name of a program or an icon, the exact one first
function spellings(name) {
    const low = String(name ?? "").trim().toLowerCase();
    const bare = low.replace(/\.(desktop|png|svgz?|xpm|ico|exe|appimage)$/, "");
    const base = bare.slice(bare.lastIndexOf("/") + 1);
    const withoutVersion = base.replace(/[-_ ]v?\d+(\.\d+)*$/, "");
    return [...new Set([low, bare, base, base.replace(/ /g, "-"), base.slice(base.lastIndexOf(".") + 1), withoutVersion])].filter(Boolean);
}

function address(path) {
    return path ? `file://${path.split("/").map(encodeURIComponent).join("/")}` : "";
}
