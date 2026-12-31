import QtQuick.Controls
import Caelestia.Config
import Caelestia.Scheme
import qs.components.controls

IconButton {
    id: root

    property string hint

    ToolTip.visible: root.hovered && root.hint !== ""
    ToolTip.delay: 500
    ToolTip.text: root.hint
    shapeMorph: true
    isRound: true
    inactiveColour: Colours.palette.primaryContainer
    inactiveOnColour: Colours.palette.onPrimaryContainer
    implicitWidth: implicitHeight + Tokens.padding.small * 2
    padding: Tokens.padding.small
}
