// SPDX-License-Identifier: GPL-3.0-or-later
// Desktop icons in the look of Windows 11. What they do: shell/pieces/desktop.
import QtQuick
import qs.pieces.desktop
import "../../../styles/windows"

DesktopIcons {
    id: root

    function syncTheme(): void {
        Looks.sync(root.tokens, root.services, root.bus);
    }

    Component.onCompleted: root.syncTheme()
    onTokensChanged: root.syncTheme()

    skin: DeskSkin {}
}
