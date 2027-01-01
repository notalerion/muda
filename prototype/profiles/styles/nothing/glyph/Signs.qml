// SPDX-License-Identifier: GPL-3.0-or-later
// Finished line signs of known programs. signs.json is written by modules/icons/signs.py
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var names: ({})
    property var signs: ({})

    function plain(name: string): string {
        return name.toLowerCase().replace(/^.*\//, "").replace(/\.(desktop|png|svgz?|xpm)$/, "").replace(/^(org|com|io|net|app|dev|de)\.[^.]+\./, "");
    }

    function find(known: list<string>): string {
        return root.names[known.find(n => root.names[n] !== undefined) ?? ""] ?? "";
    }

    function address(sign: string, ink: color): string {
        return sign ? `data:image/svg+xml;utf8,${encodeURIComponent(root.signs[sign].replace(/INK/g, String(ink)))}` : "";
    }

    FileView {
        path: Qt.resolvedUrl("signs.json").toString().replace(/^file:\/\//, "")
        onLoaded: {
            const all = JSON.parse(text());
            root.signs = all.signs;
            root.names = all.names;
            path = "";
        }
    }
}
