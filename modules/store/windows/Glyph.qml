// SPDX-License-Identifier: GPL-3.0-or-later
// The glyph of modules/services/windows, with the signs that only the store has
import QtQuick
import "parts" as Parts

Parts.Glyph {
    id: root

    readonly property var codes: ({
            "home": 0xe80f, "home-filled": 0xea8a, "talk": 0xe8bd, "create": 0xe790, "work": 0xe821, "code": 0xe943, "media": 0xe7f6, "tools": 0xe90f,
            "downloads": 0xe896, "library": 0xe8f1, "mine": 0xe71d, "popular": 0xe734, "popular-filled": 0xe735, "browsers": 0xe774, "chevron-left": 0xe76b, "folder": 0xe8b7, "network": 0xe774, "camera": 0xe722,
            "sound": 0xe767, "devices": 0xe88e, "screen": 0xe7f4, "system": 0xe770, "safe": 0xea18, "file": 0xe8a5, "info": 0xe946, "program": 0xe71d
        })
    readonly property var own: ["home", "home-filled", "talk", "talk-filled", "create", "create-filled", "work", "work-filled", "code", "code-filled", "media", "media-filled",
        "tools", "tools-filled", "downloads", "downloads-filled", "library", "library-filled", "mine", "mine-filled", "program", "program-filled", "verified-filled", "popular", "popular-filled", "browsers", "browsers-filled", "chevron-left",
        "folder", "network", "camera", "sound", "devices", "screen", "system", "safe", "file", "info"]
    readonly property bool mine: own.includes(name)

    code: root.mine ? root.codes[root.name] ?? 0 : root.usual
    picture: Qt.resolvedUrl(`${root.mine ? "" : "parts/"}icons/${root.name}.svg`)
}
