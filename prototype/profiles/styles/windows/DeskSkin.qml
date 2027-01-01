// SPDX-License-Identifier: GPL-3.0-or-later
// The icons of the desktop, their menu and questions in the look of Windows 11
import qs.pieces.desktop

DesktopSkin {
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
    border: Looks.contrast ? Looks.colors.line : Looks.dark ? "#59000000" : "#24000000"
    hint: Looks.contrast ? Looks.colors.subfg : Looks.dark ? "#C5FFFFFF" : "#9E000000"
    off: Looks.colors.disabled
    line: Looks.colors.line
    plate: Looks.colors.rowHover
    platePressed: Looks.colors.rowActive
    rowHeight: 32
    sign: Looks.dark ? "#F0F0F0" : "#303030"
    signBack: Looks.dark ? "#000000" : "#FFFFFF"

    card: Looks.contrast ? Looks.colors.bg1Base : Looks.dark ? "#2C2C2C" : "#FFFFFF"
    cardBorder: Looks.contrast ? Looks.colors.line : Looks.dark ? "#424242" : "#DCDCDC"
    foot: Looks.contrast ? Looks.colors.bg0Base : Looks.tinted(Looks.dark ? "#202020" : "#F3F3F3")
    sheet: Looks.contrast ? Looks.colors.bg1Base : Looks.tinted(Looks.dark ? "#2C2C2C" : "#F9F9F9")
    field: Looks.contrast ? Looks.colors.inputBg : Looks.dark ? "#1F1F1F" : "#FFFFFF"
    fieldBorder: Looks.contrast ? Looks.colors.line : Looks.dark ? "#5A5A5A" : "#C8C8C8"
    chosen: Looks.contrast ? Looks.colors.rowHover : Looks.dark ? "#17FFFFFF" : "#0F000000"
    button: Looks.colors.bg2Base
    buttonHover: Looks.colors.bg2Hover
    buttonPressed: Looks.colors.bg2Active
    buttonBorder: Looks.colors.bg2Border
    notice: Looks.colors.bg1Base
    noticeBorder: Looks.colors.bg0Border
}
