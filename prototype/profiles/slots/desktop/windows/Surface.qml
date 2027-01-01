// SPDX-License-Identifier: GPL-3.0-or-later
// Desktop icons in the look of Windows 11. What they do: shell/pieces/desktop.
import QtQuick
import qs.pieces.desktop
import "../../../styles/windows"

DesktopIcons {
    id: root

    Skin {
        part: root
    }

    skin: DeskSkin {}
}
