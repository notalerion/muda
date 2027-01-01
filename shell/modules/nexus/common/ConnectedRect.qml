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
    property bool bare: false
    property bool inset: Boolean((root.parent as GroupRows)?.joined)
    property bool openBelow: false
    readonly property bool clear: root.bare || root.inset

    readonly property bool kitStyled: SettingsKit.active && root.useKitChrome
    readonly property real outerRadius: root.kitStyled
        ? SettingsKit.numberValue("cardRadius", 4)
        : Tokens.rounding.extraLarge
    readonly property real innerRadius: root.kitStyled
        ? SettingsKit.numberValue("groupedRadius", root.outerRadius)
        : Tokens.rounding.extraSmall

    color: root.clear ? "transparent" : root.kitStyled
        ? SettingsKit.colorValue("cardColor", Colours.tPalette.surfaceContainer)
        : SettingsKit.kit?.bareCards ? "transparent" : Colours.tPalette.surfaceContainer
    border.width: root.kitStyled && !root.clear && !root.openBelow ? SettingsKit.numberValue("cardBorderWidth", 1) : 0
    border.color: root.kitStyled ? SettingsKit.colorValue("cardBorderColor", "transparent") : "transparent"

    topLeftRadius: root.first ? root.outerRadius : root.innerRadius
    topRightRadius: root.first ? root.outerRadius : root.innerRadius
    bottomLeftRadius: root.openBelow ? 0 : root.last ? root.outerRadius : root.innerRadius
    bottomRightRadius: root.openBelow ? 0 : root.last ? root.outerRadius : root.innerRadius

    Rectangle {
        width: parent.width
        height: 1
        visible: root.inset
        color: SettingsKit.colorValue("dividerColor", "transparent")
    }
}
