// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Text in a font, also in one that was installed after this program started
Text {
    id: root

    property var page: null
    property string family: ""
    property string file: ""
    readonly property bool known: root.page?.services?.fonts?.loaded.includes(root.family) ?? true

    font.family: !root.known && fresh.status === FontLoader.Ready ? fresh.name : root.family
    color: root.page?.kit?.fg ?? "#ffffff"
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
    elide: Text.ElideRight

    FontLoader {
        id: fresh

        source: root.known || root.file === "" ? "" : "file://" + root.file.split("/").map(encodeURIComponent).join("/")
    }
}
