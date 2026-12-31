import QtQuick
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.nexus

StyledRect {
    id: root

    property bool first: (root.parent as GroupRows)?.firstRow === root
    property bool last: (root.parent as GroupRows)?.lastRow === root
    // Opt-in flag set only by rows whose body is styled by the active kit.
    // Rows without a kit override keep Caelestia's card chrome so text/card
    // contrast stays valid even when kit polarity differs from Caelestia's scheme.
    property bool useKitChrome: false

    readonly property bool kitStyled: SettingsKit.active && root.useKitChrome
    readonly property real outerRadius: root.kitStyled
        ? SettingsKit.numberValue("cardRadius", 4)
        : Tokens.rounding.extraLarge
    readonly property real innerRadius: root.kitStyled
        ? SettingsKit.numberValue("groupedRadius", root.outerRadius)
        : Tokens.rounding.extraSmall

    color: root.kitStyled
        ? SettingsKit.colorValue("cardColor", Colours.tPalette.surfaceContainer)
        : SettingsKit.kit?.bareCards ? "transparent" : Colours.tPalette.surfaceContainer
    border.width: root.kitStyled ? SettingsKit.numberValue("cardBorderWidth", 1) : 0
    border.color: root.kitStyled ? SettingsKit.colorValue("cardBorderColor", "transparent") : "transparent"

    topLeftRadius: root.first ? root.outerRadius : root.innerRadius
    topRightRadius: root.first ? root.outerRadius : root.innerRadius
    bottomLeftRadius: root.last ? root.outerRadius : root.innerRadius
    bottomRightRadius: root.last ? root.outerRadius : root.innerRadius
}
