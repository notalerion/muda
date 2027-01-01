// SPDX-License-Identifier: GPL-3.0-or-later
// Questions of programs in the look of Windows 11
import QtQuick
import qs.pieces.desktop
import "../../../styles/windows"

AskPart {
    id: root

    function syncTheme(): void {
        Looks.sync(root.tokens, root.services, root.bus);
    }

    Component.onCompleted: root.syncTheme()
    onTokensChanged: root.syncTheme()

    skin: DeskSkin {}
}
