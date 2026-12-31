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

    skin: DesktopSkin {
        id: skin

        oneList: false
        font: Looks.font.family.ui
        fg: Looks.colors.fg
        soft: Looks.colors.subfg
        accent: Looks.colors.accent
        accentHover: Looks.colors.accentHover
        accentPressed: Looks.colors.accentActive
        accentInk: Looks.colors.accentFg
        shadow: Looks.colors.shadow
        radius: Looks.radius.large
        plateRadius: Looks.radius.medium

        mark: "#0078D4"
        tileRadius: 4

        pane: ColorUtils.applyAlpha(skin.sheet, !Looks.effectiveTransparency ? 1 : Looks.dark ? 0.82 : 0.80)
        border: Looks.dark ? "#59000000" : "#24000000"
        hint: Looks.dark ? "#C5FFFFFF" : "#9E000000"
        off: Looks.dark ? "#5DFFFFFF" : "#5C000000"
        line: Looks.dark ? "#15FFFFFF" : "#0F000000"
        plate: Looks.dark ? "#0FFFFFFF" : "#09000000"
        platePressed: Looks.dark ? "#0AFFFFFF" : "#06000000"
        rowHeight: 32
        sign: Looks.dark ? "#F0F0F0" : "#303030"
        signBack: Looks.dark ? "#000000" : "#FFFFFF"

        card: Looks.dark ? "#2C2C2C" : "#FFFFFF"
        cardBorder: Looks.dark ? "#424242" : "#DCDCDC"
        foot: Looks.tinted(Looks.dark ? "#202020" : "#F3F3F3")
        sheet: Looks.tinted(Looks.dark ? "#2C2C2C" : "#F9F9F9")
        field: Looks.dark ? "#1F1F1F" : "#FFFFFF"
        fieldBorder: Looks.dark ? "#5A5A5A" : "#C8C8C8"
        chosen: Looks.dark ? "#17FFFFFF" : "#0F000000"
        button: Looks.colors.bg2Base
        buttonHover: Looks.colors.bg2Hover
        buttonPressed: Looks.colors.bg2Active
        buttonBorder: Looks.colors.bg2Border
        notice: Looks.colors.bg1Base
        noticeBorder: Looks.colors.bg0Border
    }
}
