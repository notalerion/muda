import QtQuick
import QtQuick.Controls
import Caelestia.Config
import qs.components.controls

IconButton {
    id: root

    property AnnotationLook look: AnnotationLook {}
    property string hint

    ToolTip.visible: root.hovered && root.hint !== ""
    ToolTip.delay: 500
    ToolTip.text: root.hint
    description: root.hint || root.icon
    shapeMorph: look.soft
    isRound: look.soft
    radiusMorph: look.soft
    defaultRadius: look.buttonRadius
    checkedRadius: look.soft ? Tokens.rounding.medium : look.buttonRadius
    activeColour: look.strong
    activeOnColour: look.strongInk
    inactiveColour: look.button
    inactiveOnColour: look.buttonInk
    disabledColour: Qt.alpha(look.ink, 0.1)
    disabledOnColour: Qt.alpha(look.ink, 0.38)
    implicitWidth: implicitHeight + Tokens.padding.small * 2
    padding: Tokens.padding.small
}
