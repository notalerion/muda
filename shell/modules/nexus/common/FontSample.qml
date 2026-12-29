// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.components
import qs.modules.nexus

// Text in a font, also in one that was installed after this program started
StyledText {
    id: root

    property string family
    property string file
    readonly property bool known: SettingsKit.services?.fonts?.loaded.includes(root.family) ?? true

    font.family: !root.known && fresh.status === FontLoader.Ready ? fresh.name : root.family
    elide: Text.ElideRight

    FontLoader {
        id: fresh

        source: root.known || root.file === "" ? "" : "file://" + root.file.split("/").map(encodeURIComponent).join("/")
    }
}
