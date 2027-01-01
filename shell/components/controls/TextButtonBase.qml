// The colours and the room of a button with words
// From: TextButton.qml
import QtQuick
import Caelestia.Config
import Caelestia.Scheme

ButtonBase {
    id: root

    horizontalPadding: Tokens.padding.medium
    verticalPadding: Tokens.padding.small

    activeColour: type === ButtonBase.Filled ? Colours.palette.primary : Colours.palette.secondary
    inactiveColour: {
        if (!isToggle && type === ButtonBase.Filled)
            return Colours.palette.primary;
        return type === ButtonBase.Filled ? Colours.tPalette.surfaceContainer : Colours.palette.secondaryContainer;
    }
    activeOnColour: {
        if (type === ButtonBase.Text)
            return Colours.palette.primary;
        return type === ButtonBase.Filled ? Colours.palette.onPrimary : Colours.palette.onSecondary;
    }
    inactiveOnColour: {
        if (!isToggle && type === ButtonBase.Filled)
            return Colours.palette.onPrimary;
        if (type === ButtonBase.Text)
            return Colours.palette.primary;
        return type === ButtonBase.Filled ? Colours.palette.onSurface : Colours.palette.onSecondaryContainer;
    }
}
