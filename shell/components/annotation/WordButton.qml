import Caelestia.Config
import qs.components.controls

IconTextButton {
    required property AnnotationLook look
    property bool strong

    shapeMorph: look.soft
    isRound: look.soft
    radiusMorph: look.soft
    defaultRadius: look.buttonRadius
    horizontalPadding: Tokens.padding.largeIncreased
    font: look.words
    inactiveColour: strong ? look.strong : look.button
    inactiveOnColour: strong ? look.strongInk : look.buttonInk
}
